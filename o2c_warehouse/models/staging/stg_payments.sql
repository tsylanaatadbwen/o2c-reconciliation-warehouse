WITH source AS (
    SELECT * FROM {{ source('raw_o2c', 'raw_payments') }}
)

SELECT
    UPPER(TRIM(txn_id)) AS txn_id,
    NULLIF(REPLACE(UPPER(TRIM(order_ref_id)), '#ORD-', ''), '') AS order_id,
    NULLIF(TRIM(customer_phone), '') AS customer_phone,
    TRIM(txn_type) AS txn_type,
    txn_timestamp::TIMESTAMP AS txn_timestamp,
    DATE(txn_timestamp) AS txn_date,
    gross_collected::NUMERIC(12, 2) AS gross_collected,
    gateway_fee::NUMERIC(12, 2) AS gateway_fee,
    net_settled_amount::NUMERIC(12, 2) AS net_settled_amount
FROM source