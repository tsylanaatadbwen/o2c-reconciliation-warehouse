import os
import numpy as np
import pandas as pd

os.makedirs("raw_data", exist_ok=True)
rng = np.random.default_rng(42)

# 1. PRODUCT CATALOG (True COGS and Weight)
n_skus = 25
catalog = pd.DataFrame({
    "sku_id": [f"SKU-{100 + i}" for i in range(n_skus)],
    "product_name": [f"Product_{i+1}" for i in range(n_skus)],
    "category": rng.choice(["Electronics", "Apparel", "Home", "Fitness"], size=n_skus),
    "unit_cogs": np.round(rng.uniform(12.0, 85.0, size=n_skus), 2),
    "selling_price": np.round(rng.uniform(35.0, 180.0, size=n_skus), 2),
    "true_weight_kg": np.round(rng.uniform(0.3, 4.5, size=n_skus), 2)
})
# Ensure selling price is always higher than COGS
catalog["selling_price"] = np.maximum(catalog["selling_price"], np.round(catalog["unit_cogs"] * 1.45, 2))
catalog.to_csv("raw_data/raw_catalog.csv", index=False)

# 2. WEBSITE ORDERS (50,000 rows)
n_orders = 50000
order_nums = np.arange(100001, 100001 + n_orders)
sku_idx = rng.integers(0, n_skus, size=n_orders)
qty = rng.choice([1, 2, 3], size=n_orders, p=[0.76, 0.19, 0.05])

unit_price = catalog["selling_price"].values[sku_idx]
gross_amount = np.round(unit_price * qty, 2)
discount_pct = rng.choice([0.0, 0.05, 0.10, 0.20], size=n_orders, p=[0.60, 0.15, 0.15, 0.10])
discount_amount = np.round(gross_amount * discount_pct, 2)
net_checkout_amount = np.round(gross_amount - discount_amount, 2)

# Spread dates over 90 days up to 2026-12-06
end_ts = pd.Timestamp("2026-12-06 23:00:00")
random_seconds = rng.integers(0, 90 * 24 * 3600, size=n_orders)
order_dates = end_ts - pd.to_timedelta(random_seconds, unit="s")

# Statuses (In Transit only for orders within the last 5 days)
is_recent = (end_ts - order_dates).days <= 5
status = rng.choice(["Delivered", "RTO", "Cancelled"], size=n_orders, p=[0.84, 0.11, 0.05])
status = np.where(is_recent & (rng.random(n_orders) < 0.35), "In Transit", status)

phones = [f"+92300{rng.integers(1000000, 9999999)}" for _ in range(n_orders)]
payment_method = rng.choice(["Card_Online", "COD"], size=n_orders, p=[0.55, 0.45])

orders = pd.DataFrame({
    "raw_order_id": [f"#ORD-{num}" for num in order_nums],
    "order_timestamp": order_dates,
    "customer_phone": phones,
    "sku_id": catalog["sku_id"].values[sku_idx],
    "quantity": qty,
    "payment_method": payment_method,
    "gross_amount": gross_amount,
    "discount_amount": discount_amount,
    "net_checkout_amount": net_checkout_amount,
    "order_status": status
})
orders.to_csv("raw_data/raw_orders.csv", index=False)

# 3. PAYMENT GATEWAY SETTLEMENTS
delivered_mask = orders["order_status"] == "Delivered"
settled_orders = orders[delivered_mask].copy()
settled_nums = order_nums[delivered_mask]

# Inject Trap 3: 4% of delivered orders older than 7 days have NO payout (Unsettled Cash)
days_old = (end_ts - settled_orders["order_timestamp"]).dt.days
drop_mask = (days_old > 7) & (rng.random(len(settled_orders)) < 0.04)
settled_orders = settled_orders[~drop_mask].copy()
settled_nums = settled_nums[~drop_mask]

# Gateway fee: 2.9% + $0.30 for Card, 1.5% for COD
fee_rate = np.where(settled_orders["payment_method"] == "Card_Online", 0.029, 0.015)
fixed_fee = np.where(settled_orders["payment_method"] == "Card_Online", 0.30, 0.0)
gateway_fee = np.round(settled_orders["net_checkout_amount"] * fee_rate + fixed_fee, 2)
payout_amount = np.round(settled_orders["net_checkout_amount"] - gateway_fee, 2)

# Inject Trap 1: 6% orphaned payments (blank order_id, matched only via phone + amount + date)
orphan_mask = rng.random(len(settled_orders)) < 0.06
clean_ref_ids = np.where(orphan_mask, None, settled_nums.astype(str))

settlement_lag = pd.to_timedelta(rng.integers(1, 5, size=len(settled_orders)), unit="D")

payments_main = pd.DataFrame({
    "txn_id": [f"PAY-{500000 + i}" for i in range(len(settled_orders))],
    "order_ref_id": clean_ref_ids,
    "customer_phone": settled_orders["customer_phone"].values,
    "txn_type": "Settlement",
    "txn_timestamp": settled_orders["order_timestamp"].values + settlement_lag,
    "gross_collected": settled_orders["net_checkout_amount"].values,
    "gateway_fee": gateway_fee,
    "net_settled_amount": payout_amount
})

# Inject Trap 2: 5% partial refunds (creates multiple rows per order)
refund_sample = payments_main.sample(frac=0.05, random_state=42).copy()
refund_sample["txn_id"] = [f"REF-{900000 + i}" for i in range(len(refund_sample))]
refund_sample["txn_type"] = "Partial_Refund"
refund_sample["txn_timestamp"] = refund_sample["txn_timestamp"] + pd.to_timedelta(3, unit="D")
refund_amount = np.round(refund_sample["gross_collected"] * 0.25, 2)
refund_sample["gross_collected"] = -refund_amount
refund_sample["gateway_fee"] = 0.0
refund_sample["net_settled_amount"] = -refund_amount

payments = pd.concat([payments_main, refund_sample], ignore_index=True)
payments.to_csv("raw_data/raw_payments.csv", index=False)

# 4. 3PL COURIER LOGS
shipped_mask = orders["order_status"] != "Cancelled"
shipped_orders = orders[shipped_mask].copy()
shipped_nums = order_nums[shipped_mask]
shipped_sku_idx = sku_idx[shipped_mask]

true_total_weight = np.round(catalog["true_weight_kg"].values[shipped_sku_idx] * shipped_orders["quantity"].values, 2)

# Inject Trap 4: 12% courier weight overcharges (Billing Variance)
overcharge_mask = rng.random(len(shipped_orders)) < 0.12
billed_weight = np.where(
    overcharge_mask,
    np.round(true_total_weight * rng.uniform(1.6, 2.5, size=len(shipped_orders)), 2),
    true_total_weight
)

forward_shipping = np.round(4.00 + billed_weight * 2.50, 2)
# RTO orders incur an extra 80% return-to-origin penalty
rto_penalty = np.where(shipped_orders["order_status"] == "RTO", np.round(forward_shipping * 0.80, 2), 0.0)
total_courier_charge = np.round(forward_shipping + rto_penalty, 2)

# Inject Trap 1: Bury order ID inside messy reference text
ref_notes = [
    f"Ref: ord {num} / {pm}" if i % 2 == 0 else f"PKG_#ORD-{num}_3PL"
    for i, (num, pm) in enumerate(zip(shipped_nums, shipped_orders["payment_method"]))
]

courier_main = pd.DataFrame({
    "waybill_id": [f"AWB-{700000 + i}" for i in range(len(shipped_orders))],
    "reference_note": ref_notes,
    "delivery_status": shipped_orders["order_status"].values,
    "scan_timestamp": shipped_orders["order_timestamp"].values + pd.to_timedelta(2, unit="D"),
    "billed_weight_kg": billed_weight,
    "courier_charge": total_courier_charge
})

# Inject Trap 2: 8% failed first delivery attempt (Fan-out trap)
failed_sample = courier_main.sample(frac=0.08, random_state=42).copy()
failed_sample["waybill_id"] = [f"AWB-FAIL-{i}" for i in range(len(failed_sample))]
failed_sample["delivery_status"] = "Failed_Attempt"
failed_sample["scan_timestamp"] = failed_sample["scan_timestamp"] - pd.to_timedelta(1, unit="D")
failed_sample["courier_charge"] = 2.00

# Inject 0.5% accidental duplicate courier billing
dup_sample = courier_main.sample(frac=0.005, random_state=99).copy()
dup_sample["waybill_id"] = [f"AWB-DUP-{i}" for i in range(len(dup_sample))]

courier_logs = pd.concat([courier_main, failed_sample, dup_sample], ignore_index=True)
courier_logs.to_csv("raw_data/raw_courier_logs.csv", index=False)

print("Done! Generated 4 raw files inside /raw_data:")
print(f"- raw_catalog.csv:      {len(catalog):,} rows")
print(f"- raw_orders.csv:       {len(orders):,} rows")
print(f"- raw_payments.csv:     {len(payments):,} rows")
print(f"- raw_courier_logs.csv: {len(courier_logs):,} rows")
