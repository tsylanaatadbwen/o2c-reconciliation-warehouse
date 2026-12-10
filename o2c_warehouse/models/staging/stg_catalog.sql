WITH source AS (
    SELECT * FROM {{ source('raw_o2c', 'raw_catalog') }}
)

SELECT
    UPPER(TRIM(sku_id)) AS sku_id,
    TRIM(product_name) AS product_name,
    TRIM(category) AS category,
    unit_cogs::NUMERIC(10, 2) AS unit_cogs,
    selling_price::NUMERIC(10, 2) AS selling_price,
    true_weight_kg::NUMERIC(10, 2) AS true_weight_kg
FROM source