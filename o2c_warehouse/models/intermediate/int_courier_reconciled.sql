WITH courier_raw AS (
    SELECT * FROM {{ ref('stg_courier_logs') }}
),

orders_catalog AS (
    SELECT
        o.order_id,
        (o.quantity * c.true_weight_kg) AS expected_weight_kg
    FROM {{ ref('stg_orders') }} o
    LEFT JOIN {{ ref('stg_catalog') }} c
        ON o.sku_id = c.sku_id
),

deduped_logs AS (
    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY order_id, delivery_status, scan_date, courier_charge
            ORDER BY waybill_id ASC
        ) AS dup_rank
    FROM courier_raw
    WHERE order_id IS NOT NULL
),

flagged_logs AS (
    SELECT
        *,
        CASE
            WHEN waybill_id LIKE 'AWB-DUP-%' OR dup_rank > 1 THEN 1
            ELSE 0
        END AS is_duplicate_billing
    FROM deduped_logs
),

aggregated_courier AS (
    SELECT
        order_id,
        COALESCE(
            MAX(CASE WHEN delivery_status IN ('Delivered', 'RTO') AND is_duplicate_billing = 0 THEN delivery_status END),
            MAX(delivery_status)
        ) AS final_courier_status,
        MAX(scan_timestamp) AS last_scan_timestamp,
        SUM(CASE WHEN delivery_status = 'Failed_Attempt' AND is_duplicate_billing = 0 THEN 1 ELSE 0 END) AS failed_attempt_count,
        SUM(CASE WHEN is_duplicate_billing = 1 THEN 1 ELSE 0 END) AS duplicate_waybill_count,
        MAX(CASE WHEN is_duplicate_billing = 0 THEN billed_weight_kg ELSE 0 END) AS billed_weight_kg,
        SUM(CASE WHEN is_duplicate_billing = 0 THEN courier_charge ELSE 0 END) AS valid_courier_charge,
        SUM(CASE WHEN is_duplicate_billing = 1 THEN courier_charge ELSE 0 END) AS duplicate_billing_overcharge,
        SUM(courier_charge) AS total_billed_courier_charge
    FROM flagged_logs
    GROUP BY order_id
)

SELECT
    ac.order_id,
    ac.final_courier_status,
    ac.last_scan_timestamp,
    ac.failed_attempt_count,
    ac.duplicate_waybill_count,
    oc.expected_weight_kg,
    ac.billed_weight_kg,
    (ac.billed_weight_kg - oc.expected_weight_kg) AS weight_variance_kg,
    CASE
        WHEN ac.billed_weight_kg > (oc.expected_weight_kg * 1.25) THEN TRUE
        ELSE FALSE
    END AS is_weight_overcharged,
    CASE
        WHEN ac.billed_weight_kg > (oc.expected_weight_kg * 1.25)
            THEN ROUND(ac.valid_courier_charge * (1 - (oc.expected_weight_kg / NULLIF(ac.billed_weight_kg, 0))), 2)
        ELSE 0.00
    END AS estimated_weight_overcharge_amt,
    ac.valid_courier_charge,
    ac.duplicate_billing_overcharge,
    ac.total_billed_courier_charge
FROM aggregated_courier ac
LEFT JOIN orders_catalog oc
    ON ac.order_id = oc.order_id