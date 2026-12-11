WITH payments AS (
    SELECT * FROM {{ ref('stg_payments') }}
),

orders AS (
    SELECT
        order_id,
        customer_phone,
        net_checkout_amount,
        order_timestamp
    FROM {{ ref('stg_orders') }}
),

direct_matches AS (
    SELECT
        order_id,
        txn_id,
        txn_type,
        txn_timestamp,
        gross_collected,
        gateway_fee,
        net_settled_amount,
        'Direct_ID' AS match_method
    FROM payments
    WHERE order_id IS NOT NULL
),

orphan_candidates AS (
    SELECT
        o.order_id,
        p.txn_id,
        p.txn_type,
        p.txn_timestamp,
        p.gross_collected,
        p.gateway_fee,
        p.net_settled_amount,
        'Fallback_Phone_Amount' AS match_method,
        ROW_NUMBER() OVER (
            PARTITION BY p.txn_id
            ORDER BY o.order_timestamp ASC
        ) AS match_rank
    FROM payments p
    INNER JOIN orders o
        ON p.customer_phone = o.customer_phone
        AND ABS(p.gross_collected) = o.net_checkout_amount
        AND p.txn_timestamp >= o.order_timestamp
        AND p.txn_timestamp <= o.order_timestamp + INTERVAL '14 days'
    WHERE p.order_id IS NULL
      AND o.order_id NOT IN (SELECT DISTINCT order_id FROM direct_matches)
),

all_matched_payments AS (
    SELECT
        order_id, txn_id, txn_type, txn_timestamp,
        gross_collected, gateway_fee, net_settled_amount, match_method
    FROM direct_matches

    UNION ALL

    SELECT
        order_id, txn_id, txn_type, txn_timestamp,
        gross_collected, gateway_fee, net_settled_amount, match_method
    FROM orphan_candidates
    WHERE match_rank = 1
)

SELECT
    order_id,
    MAX(match_method) AS payment_match_method,
    COUNT(txn_id) AS payment_txn_count,
    MIN(txn_timestamp) AS first_settlement_timestamp,
    SUM(CASE WHEN txn_type ILIKE '%refund%' THEN 0 ELSE gross_collected END) AS gross_paid_amount,
    SUM(CASE WHEN txn_type ILIKE '%refund%' THEN ABS(gross_collected) ELSE 0 END) AS refunded_amount,
    SUM(gateway_fee) AS total_gateway_fees,
    SUM(
        CASE
            WHEN txn_type ILIKE '%refund%' THEN -ABS(net_settled_amount)
            ELSE net_settled_amount
        END
    ) AS net_cash_settled
FROM all_matched_payments
GROUP BY order_id