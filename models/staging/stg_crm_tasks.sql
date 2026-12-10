-- Staging: 1:1 with src_crm_tasks. Rename, cast, trim. No business logic.
-- opportunity_id is normalised to null for orphan tasks so joins behave predictably.
select
    trim(task_id)                       as task_id,
    nullif(trim(opportunity_id), '')    as opportunity_id,
    trim(task_status)                   as task_status,
    cast(created_at as timestamp)       as task_created_at,
    cast(due_date as date)              as due_date,
    cast(completed_at as timestamp)     as completed_at
from {{ ref('src_crm_tasks') }}
