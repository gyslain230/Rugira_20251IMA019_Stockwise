-- ============================================================================
-- Student Name : Rugira Gyslain
-- Student ID   : 20251IMA019
-- Group        : Group [A/B/C/D - UPDATE WITH YOUR GROUP]
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Instructor   : Eric Maniraguha
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder System
-- Phase        : Phase IV - Tables, Data Loading and Validation
-- Script       : queries/phase4_test_queries.sql
-- Purpose      : Analytical validation queries covering multi-table JOINs, GROUP BY/HAVING, subqueries, views, and EXPLAIN PLAN
-- Tablespaces  : Data = STOCKWISE_DATA | Index = STOCKWISE_IDX
--                (Update tablespace names if your Phase III names differ)
-- ============================================================================

SET SERVEROUTPUT ON;
SET LINESIZE 200;
SHOW CON_NAME;

-- ============================================================================
-- QUERY 1 (MULTI-TABLE JOIN): Top 10 Best-Selling Products with Supplier Details
-- ============================================================================
SELECT p.stock_code,
       p.description,
       s.supplier_name,
       s.lead_time_days,
       SUM(oi.quantity)            AS units_sold,
       ROUND(SUM(oi.subtotal), 2)  AS total_revenue
FROM   order_items oi
       INNER JOIN orders    o ON o.order_id    = oi.order_id
       INNER JOIN products  p ON p.product_id  = oi.product_id
       LEFT  JOIN suppliers s ON s.supplier_id = p.supplier_id
WHERE  o.order_status = 'COMPLETED'
GROUP BY p.stock_code, p.description, s.supplier_name, s.lead_time_days
ORDER BY total_revenue DESC
FETCH FIRST 10 ROWS ONLY;

-- ============================================================================
-- QUERY 2 (GROUP BY + HAVING): Top International Markets Generating > 20,000 GBP
-- ============================================================================
SELECT c.country_name,
       COUNT(DISTINCT c.customer_id) AS active_customers,
       COUNT(DISTINCT o.order_id)    AS completed_orders,
       ROUND(SUM(o.total_amount), 2) AS total_revenue,
       ROUND(AVG(o.total_amount), 2) AS avg_order_value
FROM   customers c
       INNER JOIN orders o ON o.customer_id = c.customer_id
WHERE  o.order_status = 'COMPLETED'
GROUP BY c.country_name
HAVING SUM(o.total_amount) > 20000
ORDER BY total_revenue DESC;

-- ============================================================================
-- QUERY 3 (GROUP BY): Supplier Catalog Coverage & Total Inventory Valuation
-- ============================================================================
SELECT s.supplier_name,
       s.lead_time_days,
       COUNT(p.product_id)                                AS sku_count,
       SUM(p.current_stock_level)                         AS total_units_on_hand,
       ROUND(SUM(p.current_stock_level * p.unit_price),2) AS inventory_value_gbp,
       SUM(CASE WHEN p.current_stock_level <= p.reorder_level THEN 1 ELSE 0 END) AS low_stock_skus
FROM   suppliers s
       LEFT JOIN products p ON p.supplier_id = s.supplier_id AND p.is_active = 1
GROUP BY s.supplier_name, s.lead_time_days
ORDER BY inventory_value_gbp DESC;

-- ============================================================================
-- QUERY 4 (SUBQUERY - SCALAR & CORRELATED): High-Value Orders Above Customer Avg
-- ============================================================================
SELECT o.invoice_number,
       c.customer_name,
       c.country_name,
       o.order_date,
       o.total_amount,
       (SELECT ROUND(AVG(o2.total_amount), 2)
        FROM   orders o2
        WHERE  o2.customer_id = o.customer_id
          AND  o2.order_status = 'COMPLETED') AS customer_avg_order
FROM   orders o
       INNER JOIN customers c ON c.customer_id = o.customer_id
WHERE  o.order_status = 'COMPLETED'
  AND  o.total_amount > (
           SELECT AVG(o3.total_amount) * 3
           FROM   orders o3
           WHERE  o3.order_status = 'COMPLETED'
       )
ORDER BY o.total_amount DESC
FETCH FIRST 15 ROWS ONLY;

-- ============================================================================
-- QUERY 5 (SUBQUERY - EXISTS): Low-Stock Products Already Having Pending Reorders
-- ============================================================================
SELECT p.product_id,
       p.stock_code,
       p.description,
       p.current_stock_level,
       p.reorder_level
FROM   products p
WHERE  p.current_stock_level <= p.reorder_level
  AND  EXISTS (
           SELECT 1
           FROM   reorder_requests r
           WHERE  r.product_id = p.product_id
             AND  r.status = 'PENDING'
       )
ORDER BY p.current_stock_level ASC
FETCH FIRST 15 ROWS ONLY;

-- ============================================================================
-- QUERY 6 (VIEWS): Validate All Created Phase IV Views
-- ============================================================================
SELECT * FROM vw_order_fulfillment_report
WHERE  order_status = 'COMPLETED'
ORDER BY subtotal DESC
FETCH FIRST 10 ROWS ONLY;

SELECT * FROM vw_monthly_country_sales
ORDER BY sales_month DESC, gross_revenue DESC
FETCH FIRST 12 ROWS ONLY;

SELECT stock_health_status, COUNT(*) AS sku_count
FROM   vw_product_reorder_summary
GROUP BY stock_health_status;

SELECT * FROM vw_active_catalog_readonly
ORDER BY unit_price DESC
FETCH FIRST 10 ROWS ONLY;

SELECT * FROM vw_pending_reorders_check
ORDER BY request_date ASC
FETCH FIRST 10 ROWS ONLY;

-- ============================================================================
-- QUERY 7 (PROTECTED VIEW TEST): Confirm WITH READ ONLY Blocks DML
-- Expected: ORA-42399: cannot perform a DML operation on a read-only view
-- ============================================================================
BEGIN
    UPDATE vw_active_catalog_readonly
    SET    unit_price = 999.99
    WHERE  ROWNUM = 1;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('[PASS] Read-Only View Protection -> ' || SQLERRM);
END;
/

-- ============================================================================
-- QUERY 8 (EXECUTION PLAN PROOF): Index Usage on Composite & Function Indexes
-- ============================================================================
EXPLAIN PLAN SET STATEMENT_ID = 'IDX_CHECK_ORDERS' FOR
SELECT order_id, invoice_number, order_date, total_amount
FROM   orders
WHERE  order_status = 'COMPLETED'
  AND  order_date >= TIMESTAMP '2011-06-01 00:00:00'
ORDER BY order_date;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, 'IDX_CHECK_ORDERS', 'BASIC +PREDICATE +COST'));

EXPLAIN PLAN SET STATEMENT_ID = 'IDX_CHECK_COUNTRY' FOR
SELECT customer_id, customer_name, country_name
FROM   customers
WHERE  UPPER(country_name) = 'GERMANY';

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, 'IDX_CHECK_COUNTRY', 'BASIC +PREDICATE +COST'));
