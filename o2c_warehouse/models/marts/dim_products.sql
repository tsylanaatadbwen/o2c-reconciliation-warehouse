SELECT
    sku_id,
    product_name,
    category,
    unit_cogs,
    selling_price,
    true_weight_kg,
    ROUND(((selling_price - unit_cogs) / NULLIF(selling_price, 0)) * 100, 2) AS catalog_margin_pct
FROM {{ ref('stg_catalog') }}