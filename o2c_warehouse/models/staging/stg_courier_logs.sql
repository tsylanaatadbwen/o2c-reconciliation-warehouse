WITH source AS (
    SELECT * FROM {{ source('raw_o2c', 'raw_courier_logs') }}
)

SELECT
    UPPER(TRIM(waybill_id)) AS waybill_id,
    SUBSTRING(reference_note FROM '([0-9]{5,})') AS order_id,
    reference_note AS raw_reference_note,
    TRIM(delivery_status) AS delivery_status,
    scan_timestamp::TIMESTAMP AS scan_timestamp,
    DATE(scan_timestamp) AS scan_date,
    billed_weight_kg::NUMERIC(10, 2) AS billed_weight_kg,
    courier_charge::NUMERIC(12, 2) AS courier_charge
FROM source