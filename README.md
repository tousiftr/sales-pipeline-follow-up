# Sales Pipeline Follow-Up

dbt project that flags active sales opportunities needing follow-up, with a
semantic layer, data tests and a one-page Tableau dashboard.

**Stack:** dbt Core 1.8 · DuckDB · MetricFlow · Tableau

## Lineage

![Lineage](exports/Lieange.png)

## Models

| Layer | Models | Purpose |
|---|---|---|
| Staging | `stg_crm_opportunities`, `stg_crm_tasks`, `stg_opportunity_stage_history`, `stg_sales_people` | Typed and cleaned source data |
| Intermediate | `int_opportunity_latest_stage`, `int_opportunity_task_summary` | Latest stage and task activity per opportunity |
| Mart | `fct_sales_pipeline_health` | One row per opportunity with follow-up flags |

## Business rules

- **Eligible:** non-test record, active owner, Sales Rep or Sales Manager, active pipeline stage.
- **Stale:** eligible and more than 14 days in the current stage.
- **Requires follow-up:** eligible and stale, has overdue tasks, or no task activity in the last 14 days.

## Metrics

`eligible_active_pipeline_amount` · `stale_pipeline_amount` · `stale_opportunity_count` ·
`pipeline_requiring_follow_up_amount` · `stale_pipeline_rate`

## Tests

Unique and not-null keys, accepted values, row-count check against the source (no fan-out),
and rule checks such as "stale implies eligible" and "overdue tasks ≤ open tasks".

## Run

```bash
pip install -r requirements.txt
cp profiles.yml.example ~/.dbt/profiles.yml
dbt deps && dbt seed && dbt build
mf validate-configs
```

Reporting date defaults to `2026-08-20`; override with
`dbt build --vars '{reporting_date: "2026-08-25"}'`.

## Dashboard

[Tableau Public](https://public.tableau.com/app/profile/tousif.alam5602/viz/Sales_Pipeline_Follow_Up_extract/SalesPipelineFollow-Up)
· PDF in [`dashboard/`](dashboard/) · written summary in [`Summary.pdf`](Summary.pdf)
