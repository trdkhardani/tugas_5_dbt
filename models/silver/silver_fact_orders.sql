{{ config(order_by='order_id') }}

WITH source AS (
  SELECT * FROM olist.orders
  WHERE NULLIF(trimBoth(order_id), '') IS NOT NULL
),

cleaned AS (
  SELECT
    CAST(assumeNotNull(trimBoth(order_id)) AS VARCHAR)        AS order_id,
    assumeNotNull(trimBoth(customer_id))                      AS customer_id,
    assumeNotNull(trimBoth(order_status))                     AS order_status,
    parseDateTimeBestEffortOrNull(trimBoth(order_approved_at))             AS order_approved_at,
    parseDateTimeBestEffortOrNull(trimBoth(order_estimated_delivery_date)) AS order_estimated_delivery_date,
    COALESCE(NULLIF(trimBoth(order_delivered_carrier_date), ''), 'No Date Set')  AS order_delivered_carrier_date,
    COALESCE(NULLIF(trimBoth(order_delivered_customer_date), ''), 'No Date Set') AS order_delivered_customer_date
  FROM
    source
),

deduplicated AS (
  SELECT
    *,
    row_number() OVER (PARTITION BY order_id ORDER BY order_approved_at DESC) AS _row_num
  FROM
    cleaned
)

SELECT * EXCEPT (_row_num)
FROM deduplicated
WHERE _row_num = 1