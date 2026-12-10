-- Grain: one row per opportunity. Drives from stg_crm_opportunities;
-- everything else is left-joined, so no join can change the row count
-- (enforced by the unique/not_null and equal_rowcount tests).
{% set reporting_date = "cast('" ~ var('reporting_date') ~ "' as date)" %}

with opportunities as (
    select * from {{ ref('stg_crm_opportunities') }}
),

people as (
    select * from {{ ref('stg_sales_people') }}
),

latest_stage as (
    select * from {{ ref('int_opportunity_latest_stage') }}
),

tasks as (
    select * from {{ ref('int_opportunity_task_summary') }}
),

joined as (
    select
        o.opportunity_id,
        o.opportunity_name,
        o.owner_id,
        p.employee_name                         as owner_name,
        p.role                                  as owner_role,
        coalesce(p.is_active, false)            as owner_is_active,
        p.team_lead,
        p.employee_id is not null               as owner_found,
        o.amount,
        o.created_at,
        cast(o.created_at as date)              as created_date,
        o.is_test_record,

        ls.latest_stage,
        case
            when ls.latest_stage in ('New', 'Qualified', 'Proposal', 'Negotiation') then 'active'
            when ls.latest_stage = 'On Hold'      then 'on_hold'
            when ls.latest_stage = 'Closed Won'   then 'won'
            when ls.latest_stage = 'Closed Lost'  then 'lost'
            else 'unknown'
        end                                     as pipeline_category,
        ls.latest_stage_changed_at,
        {{ dbt.datediff("cast(ls.latest_stage_changed_at as date)", reporting_date, "day") }}
                                                as days_in_current_stage,

        coalesce(t.open_task_count, 0)          as open_task_count,
        coalesce(t.overdue_task_count, 0)       as overdue_task_count,
        t.latest_task_activity_at,
        {{ dbt.datediff("cast(t.latest_task_activity_at as date)", reporting_date, "day") }}
                                                as days_since_last_task_activity
    from opportunities o
    left join people       p  on o.owner_id = p.employee_id
    left join latest_stage ls on o.opportunity_id = ls.opportunity_id
    left join tasks        t  on o.opportunity_id = t.opportunity_id
),

flags as (
    select
        *,
        -- Eligible for the active pipeline: non-test, active owner,
        -- Sales Rep / Sales Manager role, and an active pipeline category.
        (
            not is_test_record
            and owner_is_active
            and owner_role in ('Sales Representative', 'Sales Manager')
            and pipeline_category = 'active'
        ) as is_eligible,

        -- Recent follow-up: last task activity within the recent-activity window
        -- (inclusive). Opportunities with no tasks have no recent activity.
        coalesce(days_since_last_task_activity <= {{ var('recent_activity_days') }}, false)
            as has_recent_follow_up
    from joined
),

final as (
    select
        *,
        -- Stale: eligible AND more than stale_threshold_days in the current stage.
        (is_eligible and days_in_current_stage > {{ var('stale_threshold_days') }})
            as is_stale,
        overdue_task_count > 0 as has_overdue_tasks
    from flags
)

select
    opportunity_id,
    opportunity_name,
    owner_id,
    owner_name,
    owner_role,
    owner_is_active,
    owner_found,
    team_lead,
    latest_stage,
    pipeline_category,
    amount,
    created_at,
    created_date,
    is_test_record,
    latest_stage_changed_at,
    days_in_current_stage,
    is_eligible,
    is_stale,
    open_task_count,
    overdue_task_count,
    has_overdue_tasks,
    latest_task_activity_at,
    days_since_last_task_activity,
    has_recent_follow_up,
    -- Requires follow-up: eligible AND (stale OR has overdue tasks OR no recent activity).
    (is_eligible and (is_stale or has_overdue_tasks or not has_recent_follow_up))
        as requires_follow_up,
    -- Human-readable reason, only populated for eligible opportunities.
    case
        when not is_eligible then null
        else nullif(concat_ws('; ',
            case when is_stale                 then 'Stale stage' end,
            case when has_overdue_tasks        then 'Overdue tasks' end,
            case when not has_recent_follow_up then 'No recent activity' end
        ), '')
    end as follow_up_reason,
    amount is null as is_missing_amount,
    cast('{{ var("reporting_date") }}' as date) as reporting_date
from final
