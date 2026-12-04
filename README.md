# tugas_5_dbt — Olist Seller Performance

A dbt project on **ClickHouse** that turns the raw [Olist Brazilian E-Commerce](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) tables into a cleaned **silver** layer and a **gold** table that scores every seller on delivery punctuality and customer reviews.

```
olist (raw)            olist_silver (cleaned)          olist_gold (business)
─────────────          ──────────────────────          ─────────────────────
orders         ──►     silver_fact_orders        ─┐
order_items    ──►     silver_fact_order_items   ─┤
order_reviews  ──►     silver_fact_order_reviews ─┼──► gold_fact_sellers_performance
sellers        ──►     silver_dim_sellers        ─┘
```

---

## Tech stack

| Component | Version / notes |
|---|---|
| dbt | 2.0 (Fusion engine) |
| Adapter | `clickhouse` (HTTP, default port 8123) |
| Warehouse | ClickHouse — raw data lives in the `olist` database |

---

## Project structure

```
tugas_5_dbt/
├── dbt_project.yml                 # project config: schemas + materializations per layer
├── profiles.yml                    # ClickHouse connection (reads env vars)
├── .env                            # connection secrets (git-ignored)
├── macros/
│   └── generate_schema_name.sql    # use custom schema names as-is (ClickHouse schema = database)
└── models/
    ├── silver/
    │   ├── silver_dim_sellers.sql
    │   ├── silver_fact_orders.sql
    │   ├── silver_fact_order_items.sql
    │   └── silver_fact_order_reviews.sql
    └── gold/
        └── gold_fact_sellers_performance.sql
```

| Layer | Database (schema) | Materialization |
|---|---|---|
| silver | `olist_silver` | `table` |
| gold | `olist_gold` | `table` |

> **Why the custom `generate_schema_name` macro?** By default dbt builds `<target_schema>_<custom_schema>` (e.g. `dev_olist_silver`). In ClickHouse a schema *is* a database, so the macro makes models land in exactly `olist_silver` / `olist_gold`.

---

## Setup

### 1. Install dbt with the ClickHouse adapter

Follow the dbt installation guide for your environment, then check:

```bash
dbt --version
```

### 2. Configure the connection

Create a `.env` file in the project root (it is git-ignored):

```dotenv
DBT_HOST=localhost
DBT_PORT=8123
DBT_USER=default
DBT_PASSWORD=your_password
DBT_SCHEMA=olist
DBT_THREADS=4
DBT_CONNECT_TIMEOUT=10
```

`profiles.yml` reads `DBT_HOST`, `DBT_PORT`, `DBT_USER`, `DBT_PASSWORD` and `DBT_SCHEMA`. If your dbt does not pick up `.env` automatically, export it into the shell:

```bash
set -a; source .env; set +a
```

### 3. Make sure the raw data exists

The models read from these ClickHouse tables:

- `olist.orders`
- `olist.order_items`
- `olist.order_reviews`
- `olist.sellers`

### 4. Verify the connection

```bash
dbt debug
```

---

## Running the project

Build everything:

```bash
dbt run
```

Build only one layer:

```bash
dbt run -s silver
```

```bash
dbt run -s gold
```

Build the gold model together with everything it depends on:

```bash
dbt run -s +gold_fact_sellers_performance
```

Preview a model without opening ClickHouse:

```bash
dbt show -s gold_fact_sellers_performance --limit 10
```

---

## Models

### Silver layer

Every silver model follows the same three-step pattern:

1. **`source`** — read the raw table and drop rows with an empty primary key.
2. **`cleaned`** — trim strings, cast types, and handle NULLs.
3. **`deduplicated`** — keep one row per key using `row_number()`.

#### `silver_dim_sellers`

One row per seller. **Key:** `seller_id`

| Column | Type | Notes |
|---|---|---|
| `seller_id` | String | trimmed |
| `seller_zip_code_prefix` | UInt64 | |
| `seller_city` | String | trimmed |
| `seller_state` | String | trimmed |

#### `silver_fact_orders`

One row per order. **Key:** `order_id`

| Column | Type | Notes |
|---|---|---|
| `order_id` | String | |
| `customer_id` | String | |
| `order_status` | String | e.g. `delivered`, `canceled` |
| `order_approved_at` | Nullable(DateTime) | NULL for the ~160 orders that were never approved |
| `order_estimated_delivery_date` | Nullable(DateTime) | |
| `order_delivered_carrier_date` | String | `'No Date Set'` when missing |
| `order_delivered_customer_date` | String | `'No Date Set'` when missing |

#### `silver_fact_order_items`

One row per item in an order. **Key:** `(order_id, order_item_id)`

`order_item_id` is the item's position *within* its order (1, 2, 3, …), so it is only unique together with `order_id`.

| Column | Type | Notes |
|---|---|---|
| `order_id` | String | |
| `order_item_id` | UInt64 | item number within the order |
| `product_id` | String | |
| `seller_id` | String | |
| `shipping_limit_date` | String | |
| `price` | Float64 | |
| `freight_value` | Float64 | |

#### `silver_fact_order_reviews`

One row per review. **Key:** `review_id`

| Column | Type | Notes |
|---|---|---|
| `review_id` | String | |
| `order_id` | String | an order can have more than one review |
| `review_score` | UInt64 | 1–5 |
| `review_comment_title` | String | `'Untitled'` when missing |
| `review_comment_message` | String | `'No Message'` when missing |
| `review_creation_date` | Nullable(DateTime) | |
| `review_answer_timestamp` | Nullable(DateTime) | |

### Gold layer

#### `gold_fact_sellers_performance`

One row per seller, scoring delivery punctuality and customer satisfaction. **Sort key:** `label_category`

| Column | Description |
|---|---|
| `seller_id` | Seller identifier |
| `late_deliveries_count` | Delivered orders that arrived **after** the estimated delivery date |
| `all_orders_count` | All **delivered** orders of the seller (orders with both a delivered date and an estimated date) |
| `late_delivery_rate` | `late_deliveries_count / all_orders_count`, rounded to 4 decimals |
| `average_review_score` | Average review score over the seller's delivered orders (`nan` when the seller has no reviews) |
| `label_category` | `1`, `2` or `3` — see the rules below |
| `performance_status` | Readable version of `label_category` |

**Labelling rules** (checked top to bottom):

| `label_category` | `performance_status` | Rule |
|---|---|---|
| 1 | Critical | `late_delivery_rate >= 0.2` **and** `average_review_score < 3` |
| 2 | Needs Evaluation | `late_delivery_rate >= 0.1` **or** `average_review_score < 3.5` |
| 3 | Good | everything else |

**How it is built:**

1. **`delivered_orders`** — orders that have a delivered date and an estimated date. The delivered date is parsed from String into DateTime.
2. **`order_reviews`** — review scores averaged to **one row per order**, so orders with several reviews are not counted more than once.
3. **`seller_orders`** — `DISTINCT (seller_id, order_id)` with an `is_late` flag, so an order with several items from the same seller is counted **once**.
4. **Final select** — joins sellers → seller_orders → reviews (`LEFT JOIN`, so orders without a review still count) and aggregates with `countIf` / `count` / `avgIf`.

**Current result** (2,970 sellers):

| performance_status | sellers |
|---|---|
| Critical | 66 |
| Needs Evaluation | 892 |
| Good | 2,012 |

---

## ClickHouse notes

These ClickHouse behaviours caused errors during development and are worth knowing when changing the models:

- **`assumeNotNull()` does not remove NULLs.** It turns them into the type's default value (`''` for String). Casting that `''` to a timestamp fails with `CANNOT_PARSE_DATETIME`. Use `parseDateTimeBestEffortOrNull()` or `COALESCE` instead.
- **`CAST(x AS VARCHAR)` fails on NULL**, because the target type is not Nullable. Replace the NULL first: `COALESCE(NULLIF(trimBoth(x), ''), 'default')`.
- **SELECT aliases are visible in `WHERE`.** If an alias has the same name as a source column, `WHERE` uses the alias. Give derived columns new names (e.g. `delivered_at`).
- **`LEFT JOIN` fills missing rows with default values, not NULL** (unless `join_use_nulls = 1`). That is why the gold model uses `avgIf(..., r.order_id != '')` instead of `AVG(...)`.
- **CTE aliases are local.** A table alias defined in the outer query (e.g. `o`) cannot be used inside a CTE.
