# Sales Pipeline Follow-up — dbt Project

A governed dbt dataset that identifies active sales opportunities needing follow-up,
with a reusable semantic layer, tests, documentation, a dashboard exposure, and a
one-page visualization.

**Stack:** dbt Core 1.8.9 · dbt-duckdb 1.8.4 · MetricFlow (dbt-metricflow 0.7.1) · DuckDB.

---

## How to run

```bash
python -m venv .venv
# Windows:        .venv\Scripts\activate
# macOS / Linux:  source .venv/bin/activate

pip install -r requirements.txt          # dbt-core + dbt-duckdb + mf CLI
cp profiles.yml.example ~/.dbt/profiles.yml   # Windows: copy to %USERPROFILE%\.dbt\profiles.yml

dbt deps        # install dbt_utils
dbt seed        # load the 4 source CSVs into DuckDB
dbt build       # run all models + tests in DAG order

dbt parse               # writes target/semantic_manifest.json
mf validate-configs     # validate the semantic layer
mf list metrics
```

The reporting "as of" date is a project variable (default `2026-08-20`). Override it at run time:

```bash
dbt build --vars '{reporting_date: "2026-08-25"}'
```

> On Windows, run the `mf` commands with UTF-8 output enabled (the CLI prints unicode):
> `set PYTHONUTF8=1` (cmd) or `$env:PYTHONUTF8=1` (PowerShell).

---

## Model design and final grain

```
seeds (raw CSVs)
  └─ staging/        1:1 typed & cleaned views (rename, cast, trim — no business logic)
       stg_crm_opportunities, stg_crm_tasks, stg_opportunity_stage_history, stg_sales_people
  └─ intermediate/   reusable building blocks (views)
       int_opportunity_latest_stage   — latest stage per opportunity (deduped, tie-broken)
       int_opportunity_task_summary   — task counts + latest activity per opportunity
  └─ marts/
       fct_sales_pipeline_health      — one row per opportunity (table)
```

**Final grain: one row per opportunity (`opportunity_id`), 20 rows.** The mart drives from
the opportunity list and **left-joins** people, latest stage and the task summary, so no join
can change the row count. The grain is enforced by `unique` + `not_null` on `opportunity_id`
and a `dbt_utils.equal_rowcount` test against `stg_crm_opportunities`.

Key business logic (all defined once, in the mart):

- **Pipeline category** — `active` (New/Qualified/Proposal/Negotiation), `on_hold`, `won`,
  `lost`, else `unknown` (incl. opportunities with no stage history).
- **Eligible** — not a test record, active owner, role Sales Representative / Sales Manager,
  and pipeline category `active`.
- **Stale** — eligible and more than 14 days in the current stage.
- **Overdue task** — open (status ≠ Completed), has a due date, due date before the reporting date.
- **Recent follow-up** — last task activity within 14 days (inclusive). Activity = latest task
  completion; if an opportunity has no completed task, its latest task creation is used instead.
- **Requires follow-up** — eligible and (stale OR has overdue tasks OR no recent follow-up).

### Semantic layer

A semantic model (`sales_pipeline_health`) is built on the mart using the dbt 1.8 /
dbt-semantic-interfaces spec: a **primary `opportunity` entity**, `created_at` as the default
time dimension, and categorical dimensions for team lead, owner, pipeline category, eligibility,
staleness and follow-up status. Five documented metrics:

| Metric | Type | Definition |
|---|---|---|
| `eligible_active_pipeline_amount` | simple (sum) | Σ amount where `is_eligible` |
| `stale_pipeline_amount` | simple (sum) | Σ amount where `is_stale` |
| `stale_opportunity_count` | simple (count distinct) | distinct opportunities where `is_stale` |
| `pipeline_requiring_follow_up_amount` | simple (sum) | Σ amount where `requires_follow_up` (task-related metric) |
| `stale_pipeline_rate` | ratio | `stale_pipeline_amount` ÷ `eligible_active_pipeline_amount` (amount-weighted) |

### Tests and documentation

Every model and column is documented in YAML. Tests include:

- **Grain / keys:** `unique` + `not_null` on `opportunity_id` (mart and intermediate),
  `dbt_utils.equal_rowcount` (mart vs. opportunity source).
- **Accepted values:** `pipeline_category` ∈ {active, on_hold, won, lost, unknown}.
- **Business invariants** (`dbt_utils.expression_is_true`): `overdue_task_count <= open_task_count`;
  stale ⇒ eligible; requires-follow-up ⇒ eligible.
- **Singular test:** `assert_stale_implies_eligible.sql`.
- **Data-quality warnings** (severity `warn`, intentionally non-blocking): owner / task
  relationship tests that surface the data gaps below, plus an `accepted_values` on `task_status`.

### Exposure

`sales_pipeline_follow_up_dashboard` (type `dashboard`) depends on `fct_sales_pipeline_health`,
documenting dashboard lineage back to the mart.

---

## Assumptions and data issues

| # | Issue | Records | Decision |
|---|---|---|---|
| 1 | No reporting date in the brief | — | `var('reporting_date')`, default `2026-08-20` (latest activity in the data); overridable at run time. |
| 2 | Owner not in sales people | OPP-013 (E404) | Left join keeps the row; owner treated as not active → not eligible. `owner_found = false`. |
| 3 | Inactive owners holding open deals | OPP-007, OPP-012 | Not eligible. Flagged for reassignment. |
| 4 | Ineligible roles | OPP-008 (SDR), OPP-009 (Account Executive) | Not eligible, per definition. |
| 5 | Test record | OPP-015 | Not eligible. |
| 6 | Stage not in the mapping | OPP-019 ("Discovery") | Category `unknown`, not eligible. |
| 7 | Two stage events, identical timestamp | OPP-020 (Proposal, Negotiation) | Tie-break on higher `stage_event_id` → Negotiation. |
| 8 | Null amount on an eligible deal | OPP-010 | Row kept; counted in counts, excluded from amount sums. |
| 9 | Tasks with no opportunity | T025, T026 | Excluded from task metrics; surfaced by a warn-level relationship test. |
| 10 | Open task with null due date | T014 | Counts as open, never overdue. |
| 11 | Day arithmetic | all | Calendar-day difference between dates. "More than 14 days" = `> 14`; "last 14 days" = `<= 14` (inclusive). |
| 12 | 14-day boundary | OPP-004 (task 14 days ago → recent), OPP-011 (14 days in stage → not stale) | Direct result of the inclusive/exclusive rules above. |
| 13 | Recent-activity fallback | opps with no completed task | Use latest task `created_at`; opps with no tasks have no recent activity. |
| 14 | Timezone | all | Timestamps treated as a single business timezone (none provided in source). |

---

## Validation performed

All commands were run locally; full output is saved under [`validation/`](validation/).

```
dbt seed     → PASS=4
dbt build    → PASS=43  WARN=1  ERROR=0   (1 intentional warn: OPP-013 owner E404 not in sales people)
mf validate-configs → semantic manifest, models, dimensions, entities, measures, metrics: 0 errors, 0 warnings
```

Metric values from `mf query` (reporting date 2026-08-20) — these are the numbers shown on the dashboard:

| KPI | `mf query` | Dashboard |
|---|---|---|
| Eligible active pipeline amount | 1,070,000 | $1.07M |
| Stale pipeline amount | 739,000 | $739K |
| Stale opportunity count | 6 | 6 |
| Stale pipeline rate | 0.691 | 69.1% |
| Pipeline requiring follow-up amount | 849,000 | $849K |

By team lead:

| Team lead | Eligible | Stale | Stale rate | Requires follow-up |
|---|---|---|---|---|
| Morgan Lee | 458,000 | 335,000 | 73.1% | 335,000 |
| Jordan Smith | 443,000 | 345,000 | 77.9% | 345,000 |
| Casey Nguyen | 169,000 | 59,000 | 34.9% | 169,000 |

---

## Dashboard

One-page dashboard in [`dashboard/dashboard.pdf`](dashboard/dashboard.pdf)
(source: [`dashboard/dashboard.html`](dashboard/dashboard.html); preview below). It reads from
the exported mart ([`dashboard/fct_sales_pipeline_health.csv`](dashboard/fct_sales_pipeline_health.csv))
and uses the same metric definitions as the semantic layer.

![Dashboard](dashboard/dashboard.png)

It covers the KPI summary, team-lead comparison, pipeline bottleneck by stage, and the
follow-up queue, plus:

- **Risk:** 69% of eligible pipeline value is stale, concentrated in two deals — OPP-006
  Wide World Importers ($300K, 51 days in Proposal) and OPP-003 Fabrikam platform ($210K,
  50 days in Negotiation, 62 days with no task activity), together ~69% of the stale amount.
  Jordan Smith's team carries the highest stale rate (77.9%).
- **Action:** run a weekly follow-up-queue review (largest deals first) and require every active
  opportunity to carry an open next-step task with a due date; in parallel, fix the data gaps —
  reassign inactive-owner deals (OPP-007, OPP-012), map OPP-013's unknown owner (E404), and
  fill OPP-010's missing amount.

---

## Limitations and next steps

- Reporting date is a variable; in production, default it to `current_date` and schedule daily.
- Snapshot the mart daily to trend staleness over time.
- Add dbt source freshness checks once the sources are live tables rather than seeds.
- Fix upstream data quality: owner master data (E404), the stage picklist ("Discovery"),
  and a required `amount`.
- Consider incremental materialization for the task models if task volume grows.
- Confirm with Sales Ops whether "recent follow-up" should also credit recently *created*
  open tasks, not only completed/created activity.
