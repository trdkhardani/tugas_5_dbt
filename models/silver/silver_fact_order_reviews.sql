{{ config(order_by='review_id') }}

WITH source AS (
  SELECT * FROM olist.order_reviews
  WHERE NULLIF(trimBoth(review_id), '') IS NOT NULL
),

cleaned AS (
  SELECT
    CAST(assumeNotNull(trimBoth(review_id)) AS VARCHAR)       AS review_id,
    assumeNotNull(trimBoth(order_id))                      AS order_id,
    toUInt64(assumeNotNull(review_score))                   AS review_score,
    COALESCE(NULLIF(trimBoth(review_comment_title), ''), 'Untitled')  AS review_comment_title,
    COALESCE(NULLIF(trimBoth(review_comment_message), ''), 'No Message') AS review_comment_message,
    parseDateTimeBestEffortOrNull(trimBoth(review_creation_date))             AS review_creation_date,
    parseDateTimeBestEffortOrNull(trimBoth(review_answer_timestamp)) AS review_answer_timestamp
  FROM
    source
),

deduplicated AS (
  SELECT
    *,
    row_number() OVER (PARTITION BY review_id ORDER BY review_creation_date DESC) AS _row_num
  FROM
    cleaned
)

SELECT * EXCEPT (_row_num)
FROM deduplicated
WHERE _row_num = 1