# Order-to-Cash & Margin Reconciliation Warehouse

An end-to-end data warehouse (**Python + PostgreSQL + dbt Core + Power BI**) that matches messy e-commerce orders, payment gateway logs, and courier invoices to calculate real order-level profit and catch billing leaks.

### Key Results at a Glance
* **$7.5M Gross Sales $\rightarrow$ $2.6M True Net Profit (42.9% Margin):** Accounts for discounts, cancelled/refused orders, refunds, product cost (COGS), gateway fees, and courier charges.
* **$393.8K in Cash Leaks Isolated Across 7,411 Orders:**
  * **$215.2K Unsettled Receivables:** Delivered orders older than 7 days with missing payment payouts.
  * **$115.3K RTO Logistics Loss:** Forward and return shipping fees lost on refused Cash-on-Delivery orders.
  * **$60.1K Weight Overcharges:** Courier shipments billed at 1.6x–2.5x actual product catalog weight.
  * **$3.2K Duplicate Courier Billing:** Duplicate waybill invoices (`AWB-DUP-`) charged for the same order.

---

### Pipeline Architecture

```mermaid
flowchart LR
    A[Raw Logs in PostgreSQL<br/>50K Orders · 41.4K Payments<br/>51.5K Courier Events] --> B[dbt Staging<br/>Key Cleaning & Regex IDs]
    B --> C[dbt Intermediate<br/>1-Row-Per-Order Reconciliation<br/>& Fallback Phone Matching]
    C --> D[Star Schema Marts<br/>fct_orders · dim_products · dim_dates<br/>12 Automated dbt Tests]
    D --> E[Power BI Report<br/>Gross-to-Net P&L & Dispute Queue]
```

### What Was Solved in the Backend (dbt + PostgreSQL)

* Eliminated Join Fan-Out: Orders often have multiple payment events and multiple courier attempts. Intermediate dbt models aggregate payments and courier logs to a strict 1-row-per-order grain before joining, preventing inflated revenue and shipping totals.

* Recovered Orphaned Payments: 6% of payment gateway records arrived with missing (NULL) order IDs. Built a fallback matching rule linking them by customer phone number, exact payment amount, and a 14-day settlement window.

* Extracted Messy Courier Keys: Parsed inconsistent order IDs embedded inside courier text notes using regular expressions and flagged duplicate AWB-DUP- waybills automatically.

* Automated Data Quality & Leak Audits: Built 12 dbt tests (11 PASS, 1 WARN, 0 ERROR) validating primary keys, foreign keys, and an active audit test (ware_cash_leaks) that isolates every leaking order for Finance disputes.


#### Visual Proof
1. Gross-to-Net P&L Overview (Power BI)
2. Cash Leaks & Order-Level Dispute Queue (Power BI)
3. Star Schema Data Model (analytics Schema + Disconnected Waterfall Bridge)
4. Automated dbt Build & Cash Leak Audit Tests

### Repository Structure
```text
├── scripts/
│   ├── generate_data.py        # Generates 50K orders + realistic payment & courier anomalies
│   └── load_raw_data.py        # Loads raw tables into Supabase PostgreSQL (raw schema)
├── o2c_warehouse/
│   ├── models/
│   │   ├── staging/            # Key standardization, regex extraction, decimal casting
│   │   ├── intermediate/       # Entity matching, fan-out prevention, profit & leak calculations
│   │   └── marts/              # Star Schema (fct_orders, dim_products, dim_dates) + schema.yml
│   └── tests/
│       └── ware_cash_leaks.sql # Automated dbt audit test flagging 7,411 leaking orders
├── powerbi/
│   └── o2c_margin_reconciliation.pbix
└── docs/                       # Dashboard, Star Schema, and dbt test screenshots
