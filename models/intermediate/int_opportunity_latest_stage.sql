-- One row per opportunity that has stage history.
-- The latest event wins; ties on changed_at are broken by the higher
-- stage_event_id (see OPP-020: Proposal and Negotiation share a timestamp,
-- Negotiation has the higher id and is treated as the current stage).
with ranked as (
    select
        opportunity_id,
        stage_name,
        changed_at,
        row_number() over (
            partition by opportunity_id
            order by changed_at desc, stage_event_id desc
        ) as rn
    from {{ ref('stg_opportunity_stage_history') }}
)

select
    opportunity_id,
    stage_name  as latest_stage,
    changed_at  as latest_stage_changed_at
from ranked
where rn = 1
