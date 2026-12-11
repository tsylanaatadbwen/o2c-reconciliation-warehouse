SELECT
    -- Primary & Foreign Keys (joins to dim_products and dim_dates)
    order_id,
    raw_order_id,
    sku_id,
    order_date,
    order_timestamp,
    last_scan_timestamp,
    first_settlement_timestamp,

    -- Order & Reconciliation Attributes
    customer_phone,
    payment_method,
    effective_order_status,
    payment_match_method,
    payment_txn_count,
    failed_attempt_count,
    duplicate_waybill_count,

    -- Gross-to-Net Waterfall Measures
    quantity,
    gross_amount,
    discount_amount,
    net_checkout_amount,
    rto_cancelled_revenue_loss,
    refunded_amount,
    realized_net_revenue,
    total_cogs,
    gateway_fees,
    courier_logistics_cost,
    true_net_profit,

    -- Cash Leakage & Audit Measures
    gross_paid_amount,
    net_cash_settled,
    unsettled_receivable_amt,
    expected_weight_kg,
    billed_weight_kg,
    weight_variance_kg,
    estimated_weight_overcharge_amt,
    valid_courier_charge,
    duplicate_billing_overcharge,
    rto_logistics_loss,
    total_identifiable_leakage,

    -- Exception Flags
    is_weight_overcharged,
    is_unsettled_payout,
    is_negative_margin
FROM {{ ref('int_orders_reconciled') }}