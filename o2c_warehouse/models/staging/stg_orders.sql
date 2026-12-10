WITH source AS (
    SELECT * FROM {{ source('raw_o2c', 'raw_orders') }}
)

SELECT
    REPLACE(UPPER(TRIM(raw_order_id)), '#ORD-', '') AS order_id,
    raw_order_id AS raw_order_id,
    order_timestamp::TIMESTAMP AS order_timestamp,
    DATE(order_timestamp) AS order_date,
    NULLIF(TRIM(customer_phone), '') AS customer_phone,
    UPPER(TRIM(sku_id)) AS sku_id,
    quantity::INT AS quantity,
    TRIM(payment_method) AS payment_method,
    gross_amount::NUMERIC(12, 2) AS gross_amount,
    discount_amount::NUMERIC(12, 2) AS discount_amount,
    net_checkout_amount::NUMERIC(12, 2) AS net_checkout_amount,
    TRIM(order_status) AS order_status
FROM source