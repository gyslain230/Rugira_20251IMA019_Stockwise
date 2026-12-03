-- ============================================================================
-- Student Name : Rugira Gyslain
-- Student ID   : 20251IMA019
-- Group        : Group B
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Instructor   : Eric Maniraguha
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder System
-- Phase        : Phase IV - Tables, Data Loading and Validation
-- Script       : 07_load_tables.sql
-- Purpose      : Load cleaned staging data into all 7 3NF Oracle tables in strict parent-before-child dependency order
-- Tablespaces  : Data = STOCKWISE_DATA | Index = STOCKWISE_IDX
--                (Update tablespace names if your Phase III names differ)
-- ============================================================================

SET SERVEROUTPUT ON;
SHOW CON_NAME;

-- ============================================================================
-- LOAD ORDER (PARENT TABLES BEFORE CHILD TABLES):
--   1. SUPPLIERS
--   2. CUSTOMERS
--   3. PRODUCTS           (depends on SUPPLIERS)
--   4. ORDERS             (depends on CUSTOMERS)
--   5. ORDER_ITEMS        (depends on ORDERS, PRODUCTS)
--   6. REORDER_REQUESTS   (depends on PRODUCTS, SUPPLIERS)
--   7. INVENTORY_AUDIT_LOG(depends on PRODUCTS)
-- ============================================================================

-- ============================================================================
-- 1. LOAD SUPPLIERS (10 Realistic UK/European Retail Wholesale Vendors)
-- ============================================================================
INSERT INTO suppliers (supplier_name, contact_email, lead_time_days, is_active) VALUES ('Thames Valley Giftware Ltd',     'orders@thamesgiftware.co.uk',    4, 1);
INSERT INTO suppliers (supplier_name, contact_email, lead_time_days, is_active) VALUES ('Cotswold Home & Decor PLC',      'supply@cotswolddecor.co.uk',     5, 1);
INSERT INTO suppliers (supplier_name, contact_email, lead_time_days, is_active) VALUES ('Midlands Ceramic & Glass Co',    'sales@midlandsceramics.co.uk',   7, 1);
INSERT INTO suppliers (supplier_name, contact_email, lead_time_days, is_active) VALUES ('Northgate Paper & Craft Supply', 'dispatch@northgatecraft.co.uk',  3, 1);
INSERT INTO suppliers (supplier_name, contact_email, lead_time_days, is_active) VALUES ('EuroLink Seasonal Wholesale',    'trade@eurolinkseasonal.eu',     10, 1);
INSERT INTO suppliers (supplier_name, contact_email, lead_time_days, is_active) VALUES ('Bristol Kitchen & Dining Ltd',   'orders@bristoldining.co.uk',     6, 1);
INSERT INTO suppliers (supplier_name, contact_email, lead_time_days, is_active) VALUES ('Yorkshire Textiles & Linens',    'wholesale@yorkshirelinens.co.uk',8, 1);
INSERT INTO suppliers (supplier_name, contact_email, lead_time_days, is_active) VALUES ('Albion Garden & Outdoor Goods',  'b2b@albionoutdoor.co.uk',        9, 1);
INSERT INTO suppliers (supplier_name, contact_email, lead_time_days, is_active) VALUES ('Kensington Vintage Novelties',   'accounts@kensingtonnovelties.co.uk', 5, 1);
INSERT INTO suppliers (supplier_name, contact_email, lead_time_days, is_active) VALUES ('Benelux Direct Imports BV',      'logistics@beneluximports.nl',   12, 1);

COMMIT;

-- ============================================================================
-- 2. LOAD CUSTOMERS (Distinct anonymized CustomerIDs from cleaned UCI data)
-- ============================================================================
INSERT INTO customers (customer_id, customer_name, country_name, created_date)
SELECT customer_id,
       'Customer-' || TO_CHAR(customer_id) AS customer_name,
       MAX(country)                         AS country_name,
       TRUNC(MIN(invoice_date))             AS created_date
FROM   stg_online_retail_clean
WHERE  customer_id IS NOT NULL
GROUP BY customer_id;

COMMIT;

-- ============================================================================
-- 3. LOAD PRODUCTS (Distinct StockCodes assigned deterministically to SUPPLIERS)
-- Stock thresholds (safety_stock, reorder_level, current_stock_level) are
-- derived from real UCI sales velocity so ~12% of SKUs naturally fall at or
-- below reorder_level to power automated procurement alerts.
-- ============================================================================
INSERT INTO products (
    supplier_id,
    stock_code,
    description,
    unit_price,
    current_stock_level,
    reorder_level,
    safety_stock,
    is_active
)
WITH sku_stats AS (
    SELECT stock_code,
           MAX(description)                                                      AS description,
           MAX(unit_price) KEEP (DENSE_RANK LAST ORDER BY invoice_date)          AS latest_price,
           SUM(CASE WHEN quantity > 0 THEN quantity ELSE 0 END)                  AS total_sold,
           ROW_NUMBER() OVER (ORDER BY stock_code) - 1                           AS sku_rn
    FROM   stg_online_retail_clean
    GROUP BY stock_code
),
sup_list AS (
    SELECT supplier_id,
           ROW_NUMBER() OVER (ORDER BY supplier_id) - 1 AS sup_idx,
           COUNT(*) OVER ()                             AS sup_cnt
    FROM   suppliers
    WHERE  is_active = 1
)
SELECT sl.supplier_id,
       ss.stock_code,
       ss.description,
       ss.latest_price                                                           AS unit_price,
       -- Realistic current inventory: every 8th product starts below reorder_level for active alerts
       CASE
           WHEN MOD(ss.sku_rn, 15) = 0 THEN GREATEST(2, LEAST(10, ROUND(ss.total_sold * 0.01)))
           WHEN MOD(ss.sku_rn, 8)  = 0 THEN GREATEST(12, LEAST(25, ROUND(ss.total_sold * 0.02)))
           ELSE GREATEST(35, LEAST(800, ROUND(ss.total_sold * 0.12) + 40))
       END                                                                       AS current_stock_level,
       GREATEST(20, LEAST(150, ROUND(ss.total_sold * 0.04) + 15))                AS reorder_level,
       GREATEST(10, LEAST(75,  ROUND(ss.total_sold * 0.02) + 8))                 AS safety_stock,
       1                                                                         AS is_active
FROM   sku_stats ss
       INNER JOIN sup_list sl ON MOD(ss.sku_rn, sl.sup_cnt) = sl.sup_idx;

COMMIT;

-- ============================================================================
-- 4. LOAD ORDERS (Unique Invoice headers with reconciled Total_Amount)
-- ============================================================================
INSERT INTO orders (
    customer_id,
    invoice_number,
    order_date,
    total_amount,
    order_status
)
SELECT MAX(customer_id)                          AS customer_id,
       invoice_no                                AS invoice_number,
       MIN(invoice_date)                         AS order_date,
       SUM(ROUND(quantity * unit_price, 2))      AS total_amount,
       MAX(order_status)                         AS order_status
FROM   stg_online_retail_clean
GROUP BY invoice_no;

COMMIT;

-- ============================================================================
-- 5. LOAD ORDER_ITEMS (Junction lines linking ORDERS and PRODUCTS)
-- ============================================================================
INSERT /*+ APPEND */ INTO order_items (
    order_id,
    product_id,
    quantity,
    unit_price,
    subtotal
)
SELECT o.order_id,
       p.product_id,
       s.quantity,
       s.unit_price,
       ROUND(s.quantity * s.unit_price, 2) AS subtotal
FROM   stg_online_retail_clean s
       INNER JOIN orders   o ON o.invoice_number = s.invoice_no
       INNER JOIN products p ON p.stock_code     = s.stock_code;

COMMIT;

-- ============================================================================
-- 6. SEED INITIAL REORDER_REQUESTS (Derived from live low-stock products)
-- Populates PENDING, APPROVED, and FULFILLED requisitions respecting all CHECK
-- rules (approved_date >= request_date; PENDING has NULL approved_date).
-- ============================================================================
INSERT INTO reorder_requests (
    product_id,
    supplier_id,
    quantity_requested,
    request_date,
    approved_date,
    status
)
WITH low_stock AS (
    SELECT p.product_id,
           p.supplier_id,
           GREATEST(50, (p.reorder_level * 3) - p.current_stock_level) AS qty_req,
           ROW_NUMBER() OVER (ORDER BY p.current_stock_level ASC, p.product_id) AS rn
    FROM   products p
    WHERE  p.current_stock_level <= p.reorder_level
      AND  p.supplier_id IS NOT NULL
)
SELECT product_id,
       supplier_id,
       qty_req,
       SYSTIMESTAMP - NUMTODSINTERVAL(MOD(rn, 14) + 1, 'DAY') AS request_date,
       CASE
           WHEN MOD(rn, 3) = 0 THEN NULL
           ELSE SYSTIMESTAMP - NUMTODSINTERVAL(MOD(rn, 14), 'DAY')
       END AS approved_date,
       CASE
           WHEN MOD(rn, 3) = 0 THEN 'PENDING'
           WHEN MOD(rn, 3) = 1 THEN 'APPROVED'
           ELSE 'FULFILLED'
       END AS status
FROM   low_stock
WHERE  rn <= 60;

COMMIT;

-- ============================================================================
-- 7. SEED INITIAL INVENTORY_AUDIT_LOG (Baseline Opening Stock Audit Trail)
-- ============================================================================
INSERT INTO inventory_audit_log (
    product_id,
    action_type,
    old_stock_level,
    new_stock_level,
    old_unit_price,
    new_unit_price,
    changed_by,
    changed_at
)
SELECT product_id,
       'INITIAL_LOAD',
       0,
       current_stock_level,
       NULL,
       unit_price,
       USER,
       SYSTIMESTAMP
FROM   products;

COMMIT;

-- ============================================================================
-- 8. GATHER OPTIMIZER STATISTICS FOR ALL 7 TABLES
-- ============================================================================
BEGIN
    DBMS_STATS.GATHER_SCHEMA_STATS(ownname => USER, cascade => TRUE);
END;
/

-- ============================================================================
-- 9. QUICK LOAD SUMMARY
-- ============================================================================
SELECT 'SUPPLIERS'           AS table_name, COUNT(*) AS row_count FROM suppliers
UNION ALL SELECT 'CUSTOMERS',               COUNT(*) FROM customers
UNION ALL SELECT 'PRODUCTS',                COUNT(*) FROM products
UNION ALL SELECT 'ORDERS',                  COUNT(*) FROM orders
UNION ALL SELECT 'ORDER_ITEMS',             COUNT(*) FROM order_items
UNION ALL SELECT 'REORDER_REQUESTS',        COUNT(*) FROM reorder_requests
UNION ALL SELECT 'INVENTORY_AUDIT_LOG',     COUNT(*) FROM inventory_audit_log;
