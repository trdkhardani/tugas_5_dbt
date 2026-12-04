{{ config(order_by=['order_id', 'order_item_id']) }}

WITH source AS (
  SELECT * FROM olist.order_items
  WHERE NULLIF(order_item_id, 0) IS NOT NULL
),

cleaned AS (
  SELECT
    toUInt64(assumeNotNull(trimBoth(toString(order_item_id)))) AS order_item_id,
    CAST(assumeNotNull(trimBoth(order_id)) AS VARCHAR)        AS order_id,
    assumeNotNull(trimBoth(product_id))                      AS product_id,
    assumeNotNull(trimBoth(seller_id))                     AS seller_id,
    assumeNotNull(trimBoth(shipping_limit_date))                     AS shipping_limit_date,
    toFloat64(assumeNotNull(trimBoth(toString(price)))) AS price,
    toFloat64(assumeNotNull(trimBoth(toString(freight_value)))) AS freight_value
  FROM
    source
),

deduplicated AS (
  SELECT
    *,
    row_number() OVER (PARTITION BY order_id, order_item_id ORDER BY order_item_id ASC) AS _row_num
  FROM
    cleaned
)

SELECT * EXCEPT (_row_num)
FROM deduplicated
WHERE _row_num = 1