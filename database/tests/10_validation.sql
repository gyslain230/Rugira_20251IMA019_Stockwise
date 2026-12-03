-- ============================================================================
-- Student Name : Rugira Gyslain
-- Student ID   : 20251IMA019
-- Group        : Group [A/B/C/D - UPDATE WITH YOUR GROUP]
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Instructor   : Eric Maniraguha
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder System
-- Phase        : Phase IV - Tables, Data Loading and Validation
-- Script       : 10_validation.sql
-- Purpose      : Compare staging vs target row counts, verify zero orphans on all 7 FKs, and confirm all constraints are ENABLED/VALIDATED
-- Tablespaces  : Data = STOCKWISE_DATA | Index = STOCKWISE_IDX
--                (Update tablespace names if your Phase III names differ)
-- ============================================================================

SET SERVEROUTPUT ON;
SHOW CON_NAME;

-- ============================================================================
-- CHECK 1: STAGING VS. CLEANED VS. 3NF TARGET ROW COUNTS
-- ============================================================================
SELECT '1. STG_ONLINE_RETAIL (Raw)'       AS layer_table, COUNT(*) AS row_count FROM stg_online_retail
UNION ALL
SELECT '2. STG_ONLINE_RETAIL_CLEAN',                       COUNT(*) FROM stg_online_retail_clean
UNION ALL
SELECT '3. SUPPLIERS (Target 3NF)',                        COUNT(*) FROM suppliers
UNION ALL
SELECT '4. CUSTOMERS (Target 3NF)',                        COUNT(*) FROM customers
UNION ALL
SELECT '5. PRODUCTS (Target 3NF)',                         COUNT(*) FROM products
UNION ALL
SELECT '6. ORDERS (Target 3NF)',                           COUNT(*) FROM orders
UNION ALL
SELECT '7. ORDER_ITEMS (Target 3NF)',                      COUNT(*) FROM order_items
UNION ALL
SELECT '8. REORDER_REQUESTS (Target 3NF)',                 COUNT(*) FROM reorder_requests
UNION ALL
SELECT '9. INVENTORY_AUDIT_LOG (Target 3NF)',              COUNT(*) FROM inventory_audit_log;

-- Reconcile exact difference between STG_ONLINE_RETAIL and STG_ONLINE_RETAIL_CLEAN
SELECT step_no, step_name, rows_affected, rows_remaining
FROM   stg_cleaning_log
ORDER BY step_no;

-- Verify ORDER_ITEMS row count matches STG_ONLINE_RETAIL_CLEAN 1-to-1
SELECT (SELECT COUNT(*) FROM stg_online_retail_clean) AS clean_staging_rows,
       (SELECT COUNT(*) FROM order_items)             AS loaded_order_items,
       (SELECT COUNT(*) FROM stg_online_retail_clean) - (SELECT COUNT(*) FROM order_items) AS variance
FROM   dual;

-- ============================================================================
-- CHECK 2: ORPHAN RECORD CHECKS FOR ALL 7 FOREIGN KEYS (ALL MUST BE 0)
-- ============================================================================
SELECT 'FK_PRODUCTS_SUPPLIERS (non-null)' AS fk_checked,
       COUNT(*) AS orphan_count
FROM   products p
       LEFT JOIN suppliers s ON s.supplier_id = p.supplier_id
WHERE  p.supplier_id IS NOT NULL AND s.supplier_id IS NULL
UNION ALL
SELECT 'FK_ORDERS_CUSTOMERS (non-null)',
       COUNT(*)
FROM   orders o
       LEFT JOIN customers c ON c.customer_id = o.customer_id
WHERE  o.customer_id IS NOT NULL AND c.customer_id IS NULL
UNION ALL
SELECT 'FK_ORDER_ITEMS_ORDERS',
       COUNT(*)
FROM   order_items oi
       LEFT JOIN orders o ON o.order_id = oi.order_id
WHERE  o.order_id IS NULL
UNION ALL
SELECT 'FK_ORDER_ITEMS_PRODUCTS',
       COUNT(*)
FROM   order_items oi
       LEFT JOIN products p ON p.product_id = oi.product_id
WHERE  p.product_id IS NULL
UNION ALL
SELECT 'FK_REORDER_PRODUCTS',
       COUNT(*)
FROM   reorder_requests r
       LEFT JOIN products p ON p.product_id = r.product_id
WHERE  p.product_id IS NULL
UNION ALL
SELECT 'FK_REORDER_SUPPLIERS',
       COUNT(*)
FROM   reorder_requests r
       LEFT JOIN suppliers s ON s.supplier_id = r.supplier_id
WHERE  s.supplier_id IS NULL
UNION ALL
SELECT 'FK_INV_AUDIT_PRODUCTS',
       COUNT(*)
FROM   inventory_audit_log a
       LEFT JOIN products p ON p.product_id = a.product_id
WHERE  p.product_id IS NULL;

-- ============================================================================
-- CHECK 3: FINANCIAL RECONCILIATION (ORDERS.TOTAL_AMOUNT == SUM(ORDER_ITEMS.SUBTOTAL))
-- ============================================================================
SELECT COUNT(*) AS orders_with_total_mismatch
FROM (
    SELECT o.order_id,
           o.total_amount,
           NVL(SUM(oi.subtotal), 0) AS calc_total
    FROM   orders o
           LEFT JOIN order_items oi ON oi.order_id = o.order_id
    GROUP BY o.order_id, o.total_amount
    HAVING o.total_amount <> NVL(SUM(oi.subtotal), 0)
);

-- ============================================================================
-- CHECK 4: ALL CONSTRAINTS ENABLED, VALIDATED & ZERO SYS_C% NAMES
-- ============================================================================
SELECT status,
       validated,
       COUNT(*) AS constraint_count
FROM   user_constraints
WHERE  table_name IN (
           'SUPPLIERS', 'CUSTOMERS', 'PRODUCTS', 'ORDERS',
           'ORDER_ITEMS', 'REORDER_REQUESTS', 'INVENTORY_AUDIT_LOG'
       )
GROUP BY status, validated;

SELECT COUNT(*) AS invalid_or_disabled_constraints
FROM   user_constraints
WHERE  table_name IN (
           'SUPPLIERS', 'CUSTOMERS', 'PRODUCTS', 'ORDERS',
           'ORDER_ITEMS', 'REORDER_REQUESTS', 'INVENTORY_AUDIT_LOG'
       )
  AND  (status <> 'ENABLED' OR validated <> 'VALIDATED' OR constraint_name LIKE 'SYS_C%');
