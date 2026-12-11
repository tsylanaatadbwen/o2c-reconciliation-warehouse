WITH date_bounds AS (
    SELECT
        MIN(order_date) AS start_date,
        MAX(order_date) AS end_date
    FROM {{ ref('stg_orders') }}
),

date_spine AS (
    SELECT
        generate_series(start_date, end_date, INTERVAL '1 day')::DATE AS date_day
    FROM date_bounds
)

SELECT
    date_day,
    EXTRACT(YEAR FROM date_day)::INT AS year_num,
    EXTRACT(MONTH FROM date_day)::INT AS month_num,
    TO_CHAR(date_day, 'Mon') AS month_short,
    TO_CHAR(date_day, 'YYYY-MM') AS year_month,
    EXTRACT(DOW FROM date_day)::INT AS day_of_week_num,
    TO_CHAR(date_day, 'Dy') AS day_name,
    CASE
        WHEN EXTRACT(DOW FROM date_day) IN (0, 6) THEN TRUE
        ELSE FALSE
    END AS is_weekend
FROM date_spine