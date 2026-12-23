# Airbnb dbt Project

A practice analytics-engineering project that turns raw Airbnb data (listings, bookings, hosts) into analysis-ready tables in Snowflake, using dbt Core and a medallion architecture.

I built it to learn dbt hands-on: layered modeling, incremental loads, Jinja and macros, snapshots, and a metadata-driven way of building a wide reporting table.

## Tech stack

- **dbt Core** 1.12 with the **dbt-snowflake** adapter
- **Snowflake** as the data warehouse
- **Python** 3.12 in a virtual environment
- **Jinja** for templating and macros
- **VS Code** with the dbt Power User extension

## Architecture

The project follows the medallion pattern. Each layer has its own folder under `models/` and its own schema in Snowflake.

```mermaid
flowchart LR
    R[(RAW<br/>source tables)] --> B[Bronze<br/>incremental loads]
    B --> S[Silver<br/>cleaned and enriched]
    S --> O[Gold<br/>OBT]
    S --> E[Gold<br/>ephemeral models]
    E --> D[Snapshots<br/>SCD Type 2 dimensions]
```

| Layer      | What it does                                                  | Models                                               |
| ---------- | ------------------------------------------------------------- | ---------------------------------------------------- |
| **Source** | Raw tables declared in `sources.yml` and read with `source()` | `raw_listings`, `raw_bookings`, `raw_hosts`          |
| **Bronze** | Loads raw data as-is, incrementally                           | `bronze_listings`, `bronze_bookings`, `bronze_hosts` |
| **Silver** | Cleans, standardizes and adds derived columns using macros    | `silver_listings`, `silver_bookings`, `silver_hosts` |
| **Gold**   | Business-ready outputs: one big table, plus dimension history | `obt`, ephemeral models, snapshots                   |

## What I practiced

### Medallion modeling

Bronze, silver and gold layers, with folder-level settings (materialization and schema) in `dbt_project.yml` and per-model overrides with `config()`.

### Incremental loading

Bronze models are incremental. Each run loads only rows newer than what is already in the table, using `is_incremental()` and `{{ this }}`:

```sql
{% if is_incremental() %}
where {{ incremental_col }} > (
    select coalesce(max({{ incremental_col }}), '1900-01-01') from {{ this }}
)
{% endif %}
```

### Custom macros

Reusable SQL written once in `macros/` and called from the silver models, for example:

- `trimmer` to trim and uppercase text columns
- `multiply` to multiply two columns and round the result
- tagging logic that turns numeric values into labels (such as a price tier per night)

### Metadata-driven One Big Table (OBT)

The gold `obt` model is not a hand-written join. A Jinja list describes each table, its columns, its alias and its join condition, and loops generate the `SELECT` and `LEFT JOIN` clauses from that list:

```sql
{% set configs = [
    { "table": "...SILVER_BOOKINGS", "columns": "...", "alias": "silver_bookings" },
    { "table": "...SILVER_LISTINGS", "columns": "...", "alias": "silver_listings",
      "join_condition": "silver_bookings.listing_id = silver_listings.listing_id" },
    { "table": "...SILVER_HOSTS", "columns": "...", "alias": "silver_hosts",
      "join_condition": "silver_listings.host_id = silver_hosts.host_id" }
] %}

select
    {% for config in configs %}
        {{ config['columns'] }}{% if not loop.last %},{% endif %}
    {% endfor %}
from
    {% for config in configs %}
        {% if loop.first %}
            {{ config['table'] }} as {{ config['alias'] }}
        {% else %}
            left join {{ config['table'] }} as {{ config['alias'] }}
                on {{ config['join_condition'] }}
        {% endif %}
    {% endfor %}
```

Adding another table to the OBT means adding one entry to the list, with no change to the query logic.

### Ephemeral models

Intermediate gold models are materialized as `ephemeral`, so they are inlined into downstream queries and never created as objects in Snowflake. They select the columns each dimension needs.

### Snapshots (Slowly Changing Dimension Type 2)

Dimension history is tracked with dbt snapshots defined in YAML. dbt adds `dbt_valid_from` and `dbt_valid_to`, so each change to a record is kept as a new version:

```yaml
snapshots:
  - name: dim_bookings
    relation: ref('eph_bookings')
    config:
      schema: gold
      unique_key: BOOKING_ID
      strategy: timestamp
      updated_at: CREATED_AT
      dbt_valid_to_current: "to_date('9999-12-31')"
```

### Star schema concepts

Separating descriptive attributes (dimensions) from measures (facts), and deciding which columns belong where.

## Project structure

```
airbnbdbt/
└── dbt_project/
    ├── dbt_project.yml
    ├── analyses/          ad hoc exploration queries
    ├── macros/            custom Jinja macros
    ├── models/
    │   ├── sources/       source definitions
    │   ├── bronze/        incremental raw loads
    │   ├── silver/        cleaned and enriched models
    │   └── gold/          OBT and ephemeral models
    ├── snapshots/         SCD Type 2 definitions
    ├── seeds/
    └── tests/
```

## How to run it

1. Clone the repo and create a virtual environment:
   ```bash
   git clone https://github.com/gawon1234/airbnbdbt.git
   cd airbnbdbt/dbt_project
   python3.12 -m venv .venv
   source .venv/bin/activate
   pip install dbt-core dbt-snowflake
   ```
2. Create your own `profiles.yml` with your Snowflake connection details. It is not included in this repo, so that no credentials are published.
3. Load the raw Airbnb tables into a `RAW` schema in Snowflake.
4. Check the connection and build everything:
   ```bash
   dbt debug
   dbt build
   ```
   `dbt build` runs the models and snapshots in dependency order. To build one layer, use `dbt run --select bronze` (or `silver`, `gold`).

## What I learned

- How `source()`, `ref()` and `{{ this }}` differ, and how `ref()` lets dbt work out the build order
- The difference between folder-level config in `dbt_project.yml` and model-level config in YAML or SQL
- Where Jinja ends and SQL begins: Jinja writes the query text, Snowflake does the calculation
- How incremental models and snapshots behave on the first run compared with later runs
- Setting up dbt locally and debugging profile, connection and environment problems

## Next steps

- Add data tests (`unique`, `not_null`, `relationships`) to the silver and gold models
- Add model and column descriptions and publish the docs with `dbt docs generate`
- Replace hard-coded table names in the OBT with `ref()` so its lineage shows in the DAG
- Add a fact table to complete the star schema alongside the dimensions
