import os
import psycopg2
from dotenv import load_dotenv

# 1. Read database credentials quietly from the hidden .env file
load_dotenv()

conn = psycopg2.connect(
    host=os.getenv("DB_HOST"),
    port=os.getenv("DB_PORT"),
    dbname=os.getenv("DB_NAME"),
    user=os.getenv("DB_USER"),
    password=os.getenv("DB_PASSWORD"),
    sslmode="require"
)
cur = conn.cursor()

# 2. Create a dedicated 'raw' folder (schema) for untouched source data
cur.execute("CREATE SCHEMA IF NOT EXISTS raw;")

# 3. Define clean table structures (DROP first so re-running never creates duplicates)
ddl_statements = """
DROP TABLE IF EXISTS raw.raw_catalog CASCADE;
CREATE TABLE raw.raw_catalog (
    sku_id VARCHAR(20),
    product_name VARCHAR(100),
    category VARCHAR(50),
    unit_cogs NUMERIC(10, 2),
    selling_price NUMERIC(10, 2),
    true_weight_kg NUMERIC(10, 2)
);

DROP TABLE IF EXISTS raw.raw_orders CASCADE;
CREATE TABLE raw.raw_orders (
    raw_order_id VARCHAR(30),
    order_timestamp TIMESTAMP,
    customer_phone VARCHAR(30),
    sku_id VARCHAR(20),
    quantity INT,
    payment_method VARCHAR(30),
    gross_amount NUMERIC(12, 2),
    discount_amount NUMERIC(12, 2),
    net_checkout_amount NUMERIC(12, 2),
    order_status VARCHAR(30)
);

DROP TABLE IF EXISTS raw.raw_payments CASCADE;
CREATE TABLE raw.raw_payments (
    txn_id VARCHAR(30),
    order_ref_id VARCHAR(30),
    customer_phone VARCHAR(30),
    txn_type VARCHAR(30),
    txn_timestamp TIMESTAMP,
    gross_collected NUMERIC(12, 2),
    gateway_fee NUMERIC(12, 2),
    net_settled_amount NUMERIC(12, 2)
);

DROP TABLE IF EXISTS raw.raw_courier_logs CASCADE;
CREATE TABLE raw.raw_courier_logs (
    waybill_id VARCHAR(30),
    reference_note VARCHAR(100),
    delivery_status VARCHAR(30),
    scan_timestamp TIMESTAMP,
    billed_weight_kg NUMERIC(10, 2),
    courier_charge NUMERIC(12, 2)
);
"""
cur.execute(ddl_statements)

# 4. Bulk-stream each CSV into PostgreSQL using native COPY (fast + turns empty cells into NULL)
files_to_tables = {
    "raw_data/raw_catalog.csv": "raw.raw_catalog",
    "raw_data/raw_orders.csv": "raw.raw_orders",
    "raw_data/raw_payments.csv": "raw.raw_payments",
    "raw_data/raw_courier_logs.csv": "raw.raw_courier_logs",
}

for file_path, table_name in files_to_tables.items():
    with open(file_path, "r", encoding="utf-8") as f:
        copy_sql = f"COPY {table_name} FROM STDIN WITH (FORMAT CSV, HEADER TRUE);"
        cur.copy_expert(copy_sql, f)
    
    cur.execute(f"SELECT COUNT(*) FROM {table_name};")
    row_count = cur.fetchone()[0]
    print(f"Loaded {table_name:<22} -> {row_count:,} rows")

conn.commit()
cur.close()
conn.close()
print("\nAll 4 raw tables loaded into Supabase cleanly!")