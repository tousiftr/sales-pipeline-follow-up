# Sales Pipeline Follow-Up

dbt project that flags active sales opportunities needing follow-up.

**Stack:** dbt Core · DuckDB · MetricFlow · Tableau

## Lineage

![Lineage](exports/Lieange.png)

## Run

```bash
pip install -r requirements.txt
cp profiles.yml.example ~/.dbt/profiles.yml
dbt deps && dbt seed && dbt build
```

## Dashboard

[Tableau Public](https://public.tableau.com/app/profile/tousif.alam5602/viz/Sales_Pipeline_Follow_Up_extract/SalesPipelineFollow-Up)
