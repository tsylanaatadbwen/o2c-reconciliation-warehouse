WITH orders AS (
    SELECT * FROM {{ ref('stg_orders') }}
),

catalog AS (
    SELECT * FROM {{ ref('stg_catalog') }}
),

payments AS (
    SELECT * FROM {{ ref('int_payments_reconciled') }}
),

courier AS (
    SELECT * FROM {{ ref('int_courier_reconciled') }}
),

-- Chunk 1: Anchor the 7-day settlement grace window to the latest order date in the dataset
dataset_cutoff AS (
    SELECT MAX(order_date) AS max_order_date
    FROM orders
),

-- Chunk 2: Join all 4 sources at the 1-row-per-order grain and resolve statuses
order_base AS (
    SELECT
        o.order_id,
        o.raw_order_id,
        o.order_timestamp,
        o.order_date,
        o.customer_phone,
        o.sku_id,
        cat.product_name,
        cat.category,
        o.quantity,
        o.payment_method,
        COALESCE(c.final_courier_status, o.order_status) AS effective_order_status,
        c.last_scan_timestamp,
        p.first_settlement_timestamp,
        COALESCE(p.payment_match_method, 'Unmatched') AS payment_match_method,
        COALESCE(p.payment_txn_count, 0) AS payment_txn_count,
        COALESCE(c.failed_attempt_count, 0) AS failed_attempt_count,
        COALESCE(c.duplicate_waybill_count, 0) AS duplicate_waybill_count,

        -- Top-line checkout amounts
        o.gross_amount,
        o.discount_amount,
        o.net_checkout_amount,

        -- Payment & settlement figures
        COALESCE(p.gross_paid_amount, 0.00) AS gross_paid_amount,
        COALESCE(p.refunded_amount, 0.00) AS refunded_amount,
        COALESCE(p.total_gateway_fees, 0.00) AS gateway_fees,
        COALESCE(p.net_cash_settled, 0.00) AS net_cash_settled,

        -- Product & logistics cost figures
        CASE
            WHEN COALESCE(c.final_courier_status, o.order_status) IN ('RTO', 'Cancelled') THEN 0.00
            ELSE (o.quantity * cat.unit_cogs)
        END AS total_cogs,
        COALESCE(c.expected_weight_kg, 0.00) AS expected_weight_kg,
        COALESCE(c.billed_weight_kg, 0.00) AS billed_weight_kg,
        COALESCE(c.weight_variance_kg, 0.00) AS weight_variance_kg,
        COALESCE(c.is_weight_overcharged, FALSE) AS is_weight_overcharged,
        COALESCE(c.estimated_weight_overcharge_amt, 0.00) AS estimated_weight_overcharge_amt,
        COALESCE(c.valid_courier_charge, 0.00) AS valid_courier_charge,
        COALESCE(c.duplicate_billing_overcharge, 0.00) AS duplicate_billing_overcharge,
        COALESCE(c.total_billed_courier_charge, 0.00) AS courier_logistics_cost,

        -- Unsettled payout detection (>7 days past delivery/order with zero payment collected)
        CASE
            WHEN COALESCE(c.final_courier_status, o.order_status) = 'Delivered'
                 AND COALESCE(p.gross_paid_amount, 0.00) = 0
                 AND COALESCE(DATE(c.last_scan_timestamp), o.order_date) <= (dc.max_order_date - INTERVAL '7 days')
            THEN TRUE
            ELSE FALSE
        END AS is_unsettled_payout
    FROM orders o
    LEFT JOIN catalog cat
        ON o.sku_id = cat.sku_id
    LEFT JOIN payments p
        ON o.order_id = p.order_id
    LEFT JOIN courier c
        ON o.order_id = c.order_id
    CROSS JOIN dataset_cutoff dc
),

-- Chunk 3: Calculate Gross-to-Net (GTN) Waterfall components and cash leakage per order
final_reconciliation AS (
    SELECT
        *,
        CASE
            WHEN effective_order_status IN ('RTO', 'Cancelled') THEN net_checkout_amount
            ELSE 0.00
        END AS rto_cancelled_revenue_loss,

        CASE
            WHEN effective_order_status IN ('RTO', 'Cancelled') THEN 0.00
            ELSE (net_checkout_amount - refunded_amount)
        END AS realized_net_revenue,

        CASE
            WHEN is_unsettled_payout THEN net_checkout_amount
            ELSE 0.00
        END AS unsettled_receivable_amt,

        CASE
            WHEN effective_order_status = 'RTO' THEN courier_logistics_cost
            ELSE 0.00
        END AS rto_logistics_loss
    FROM order_base
)

SELECT
    *,
    (realized_net_revenue - total_cogs - gateway_fees - courier_logistics_cost) AS true_net_profit,
    (unsettled_receivable_amt + estimated_weight_overcharge_amt + duplicate_billing_overcharge + rto_logistics_loss) AS total_identifiable_leakage,
    CASE
        WHEN (realized_net_revenue - total_cogs - gateway_fees - courier_logistics_cost) < 0 THEN TRUE
        ELSE FALSE
    END AS is_negative_margin
FROM final_reconciliation