{{ config(severity = 'warn') }}

SELECT
    order_id,
    effective_order_status,
    is_unsettled_payout,
    is_weight_overcharged,
    duplicate_waybill_count,
    total_identifiable_leakage
FROM {{ ref('fct_orders') }}
WHERE is_unsettled_payout = TRUE
   OR is_weight_overcharged = TRUE
   OR duplicate_waybill_count > 0