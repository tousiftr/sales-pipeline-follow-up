-- Singular test: an opportunity can only be stale if it is eligible.
--- Returns offending rows; the test passes when zero rows are returned.
select opportunity_id
from {{ ref('fct_sales_pipeline_health') }}
where is_stale and not is_eligible
