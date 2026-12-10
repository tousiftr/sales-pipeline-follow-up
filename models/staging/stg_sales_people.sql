-- Staging: 1:1 with src_sales_people. Rename, cast, trim. No business logic.
select
    trim(employee_id)                   as employee_id,
    trim(employee_name)                 as employee_name,
    trim(role)                          as role,
    trim(team_lead)                     as team_lead,
    coalesce(is_active, false)          as is_active
from {{ ref('src_sales_people') }}
