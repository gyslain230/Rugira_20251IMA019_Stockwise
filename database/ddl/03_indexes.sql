-- ============================================================================
-- Student Name : Rugira Gyslain
-- Student ID   : 20251IMA019
-- Group        : Group B
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Instructor   : Eric Maniraguha
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder System
-- Phase        : Phase IV - Tables, Data Loading and Validation
-- Script       : 03_indexes.sql
-- Purpose      : Create FK, composite, function-based, and unique indexes in STOCKWISE_IDX + EXPLAIN PLAN before/after test
-- Tablespaces  : Data = STOCKWISE_DATA | Index = STOCKWISE_IDX
--                (Update tablespace names if your Phase III names differ)
-- ============================================================================

SET SERVEROUTPUT ON;
SET LINESIZE 200;
SET PAGESIZE 100;
SHOW CON_NAME;

-- ============================================================================
-- SECTION 1: EXECUTION PLAN *BEFORE* CREATING COMPOSITE INDEX
-- Run this after loading data (07_load_tables.sql) or re-run the EXPLAIN PLAN
-- section from queries/phase4_test_queries.sql to observe FULL TABLE SCAN vs
-- INDEX RANGE SCAN on 22,000+ ORDERS rows.
-- ============================================================================
EXPLAIN PLAN SET STATEMENT_ID = 'BEFORE_IDX' FOR
SELECT order_id, invoice_number, order_date, total_amount
FROM   orders
WHERE  order_status = 'COMPLETED'
  AND  order_date >= TIMESTAMP '2011-06-01 00:00:00'
ORDER BY order_date;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, 'BEFORE_IDX', 'BASIC +PREDICATE +COST'));

-- ============================================================================
-- SECTION 2: FOREIGN KEY INDEXES (ALL 7 FOREIGN KEYS)
-- Prevents full table locks during parent DELETE/UPDATE and speeds up JOINs.
-- Stored in Phase III index tablespace: STOCKWISE_IDX
-- ============================================================================
CREATE INDEX idx_products_supplier_id
    ON products (supplier_id)
    TABLESPACE stockwise_idx;

CREATE INDEX idx_orders_customer_id
    ON orders (customer_id)
    TABLESPACE stockwise_idx;

CREATE INDEX idx_order_items_order_id
    ON order_items (order_id)
    TABLESPACE stockwise_idx;

CREATE INDEX idx_order_items_product_id
    ON order_items (product_id)
    TABLESPACE stockwise_idx;

CREATE INDEX idx_reorder_product_id
    ON reorder_requests (product_id)
    TABLESPACE stockwise_idx;

CREATE INDEX idx_reorder_supplier_id
    ON reorder_requests (supplier_id)
    TABLESPACE stockwise_idx;

CREATE INDEX idx_inv_audit_product_id
    ON inventory_audit_log (product_id)
    TABLESPACE stockwise_idx;

-- ============================================================================
-- SECTION 3: COMPOSITE INDEXES (MULTI-COLUMN WHERE / ORDER BY ACCELERATION)
-- ============================================================================

-- 8. Accelerates status-filtered chronological order queries and BI date filters
CREATE INDEX idx_orders_status_date
    ON orders (order_status, order_date)
    TABLESPACE stockwise_idx;

-- 9. Accelerates automated low-stock monitor scanning active products below reorder point
CREATE INDEX idx_products_active_stock
    ON products (is_active, current_stock_level, reorder_level)
    TABLESPACE stockwise_idx;

-- 10. Accelerates Purchasing Officer's pending requisition approval queue
CREATE INDEX idx_reorder_status_date
    ON reorder_requests (status, request_date)
    TABLESPACE stockwise_idx;

-- ============================================================================
-- SECTION 4: FUNCTION-BASED & UNIQUE INDEXES
-- ============================================================================

-- 11. Unique Function-Based Index: blocks case-variant duplicate supplier emails
--     (e.g., 'Orders@vendor.co.uk' vs 'orders@vendor.co.uk')
CREATE UNIQUE INDEX idx_suppliers_upper_email
    ON suppliers (UPPER(contact_email))
    TABLESPACE stockwise_idx;

-- 12. Function-Based Index: case-insensitive regional sales filtering by country
CREATE INDEX idx_customers_upper_country
    ON customers (UPPER(country_name))
    TABLESPACE stockwise_idx;

-- 13. Function-Based Index: case-insensitive POS product lookup by description prefix
CREATE INDEX idx_products_upper_desc
    ON products (UPPER(description))
    TABLESPACE stockwise_idx;

-- ============================================================================
-- SECTION 5: GATHER STATS & EXECUTION PLAN *AFTER* CREATING COMPOSITE INDEX
-- ============================================================================
BEGIN
    DBMS_STATS.GATHER_TABLE_STATS(USER, 'ORDERS');
END;
/

EXPLAIN PLAN SET STATEMENT_ID = 'AFTER_IDX' FOR
SELECT order_id, invoice_number, order_date, total_amount
FROM   orders
WHERE  order_status = 'COMPLETED'
  AND  order_date >= TIMESTAMP '2011-06-01 00:00:00'
ORDER BY order_date;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, 'AFTER_IDX', 'BASIC +PREDICATE +COST'));

-- ============================================================================
-- SECTION 6: VERIFY ALL INDEXES AND THEIR TABLESPACE
-- ============================================================================
SELECT index_name,
       table_name,
       index_type,
       uniqueness,
       tablespace_name,
       status
FROM   user_indexes
WHERE  table_name IN (
           'SUPPLIERS', 'CUSTOMERS', 'PRODUCTS', 'ORDERS',
           'ORDER_ITEMS', 'REORDER_REQUESTS', 'INVENTORY_AUDIT_LOG'
       )
ORDER BY table_name, index_name;
