{{ config(order_by='seller_id') }}

WITH source AS (
  SELECT * FROM olist.sellers
  WHERE NULLIF(trimBoth(seller_id), '') IS NOT NULL
),

cleaned AS (
  SELECT
    CAST(assumeNotNull(trimBoth(seller_id)) AS VARCHAR)       AS seller_id,
    toUInt64(assumeNotNull(trimBoth(toString(seller_zip_code_prefix)))) AS seller_zip_code_prefix,
    assumeNotNull(trimBoth(seller_city))                      AS seller_city,
    assumeNotNull(trimBoth(seller_state))                     AS seller_state
  FROM
    source
),

deduplicated AS (
  SELECT
    *,
    row_number() OVER (PARTITION BY seller_id ORDER BY seller_state DESC) AS _row_num
  FROM
    cleaned
)

SELECT * EXCEPT (_row_num)
FROM deduplicated
WHERE _row_num = 1