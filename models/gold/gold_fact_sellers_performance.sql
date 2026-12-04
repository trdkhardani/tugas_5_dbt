{{ config(order_by='label_category') }}

WITH delivered_orders AS (
  SELECT
    order_id,
    parseDateTimeBestEffort(order_delivered_customer_date) AS delivered_at,
    assumeNotNull(order_estimated_delivery_date)           AS estimated_at
  FROM
    {{ ref('silver_fact_orders') }} o
  WHERE
    o.order_delivered_customer_date <> 'No Date Set'
    AND
    o.order_estimated_delivery_date IS NOT NULL
),

order_reviews AS (
  SELECT
    order_id,
    AVG(review_score) AS review_score
  FROM
    {{ ref('silver_fact_order_reviews') }}
  GROUP BY order_id
),

seller_orders AS (
  SELECT DISTINCT
    oi.seller_id AS seller_id,
    fo.order_id  AS order_id,
    fo.delivered_at > fo.estimated_at AS is_late
  FROM
    {{ ref('silver_fact_order_items') }} oi
  INNER JOIN delivered_orders fo ON oi.order_id = fo.order_id
)

SELECT
  s.seller_id                                   AS seller_id,
  countIf(so.is_late)                           AS late_deliveries_count,
  count()                                       AS all_orders_count,
  round(late_deliveries_count / all_orders_count, 4) AS late_delivery_rate,
  avgIf(r.review_score, r.order_id != '')       AS average_review_score,
  CASE
    WHEN late_delivery_rate >= 0.2 AND average_review_score < 3 THEN 1
    WHEN late_delivery_rate >= 0.1 OR average_review_score < 3.5 THEN 2
    ELSE 3
  END AS label_category,
  CASE
    WHEN label_category = 1 THEN 'Critical'
    WHEN label_category = 2 THEN 'Needs Evaluation'
    ELSE 'Good'
  END AS performance_status
FROM
  {{ ref('silver_dim_sellers') }} s
INNER JOIN seller_orders so ON s.seller_id = so.seller_id
LEFT JOIN order_reviews r ON so.order_id = r.order_id
GROUP BY s.seller_id
ORDER BY
  label_category DESC
