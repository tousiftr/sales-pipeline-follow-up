-- One row per opportunity that has tasks. Orphan tasks (null opportunity_id)
-- are excluded from all task metrics.
{% set reporting_date = "cast('" ~ var('reporting_date') ~ "' as date)" %}

with tasks as (
    select
        *,
        task_status <> 'Completed' as is_open
    from {{ ref('stg_crm_tasks') }}
    where opportunity_id is not null
),

flagged as (
    select
        *,
        -- Overdue = open, has a due date, and the due date is before the reporting date.
        (is_open and due_date is not null and due_date < {{ reporting_date }}) as is_overdue
    from tasks
)

select
    opportunity_id,
    count(*)                                            as task_count,
    sum(case when is_open    then 1 else 0 end)         as open_task_count,
    sum(case when is_overdue then 1 else 0 end)         as overdue_task_count,
    max(completed_at)                                   as latest_task_completed_at,
    max(task_created_at)                                as latest_task_created_at,
    -- Recent-follow-up basis: use latest completion; if no task was ever
    -- completed, fall back to the latest task creation timestamp.
    coalesce(max(completed_at), max(task_created_at))   as latest_task_activity_at
from flagged
group by opportunity_id
