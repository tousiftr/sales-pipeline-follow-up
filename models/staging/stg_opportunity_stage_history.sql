-- Staging: 1:1 with src_opportunity_stage_history. Rename, cast, trim.
select
    stage_event_id,
    trim(opportunity_id)                as opportunity_id,
    trim(stage_name)                    as stage_name,
    cast(changed_at as timestamp)       as changed_at
from {{ ref('src_opportunity_stage_history') }}
