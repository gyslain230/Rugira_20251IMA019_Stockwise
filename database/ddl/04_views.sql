-- ============================================================================
-- Student Name : Rugira Gyslain
-- Student ID   : 20251IMA019
-- Group        : Group B
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Instructor   : Eric Maniraguha
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder System
-- Phase        : Phase IV - Tables, Data Loading and Validation
-- Script       : 04_views.sql
-- Purpose      : Create 4 analytical, summary, and protected views (WITH READ ONLY & WITH CHECK OPTION) and verify each
-- Tablespaces  : Data = STOCKWISE_DATA | Index = STOCKWISE_IDX
--                (Update tablespace names if your Phase III names differ)
-- ============================================================================

SET SERVEROUTPUT ON;
SHOW CON_NAME;

-- ============================================================================
-- VIEW 1 (REPORTING VIEW — MULTI-TABLE JOIN)
-- Purpose: Unified order fulfillment line-item report joining ORDERS, CUSTOMERS,
--          ORDER_ITEMS, PRODUCTS, and SUPPLIERS (preserving guest POS checkouts
--          and unassigned-supplier products via LEFT JOIN).
-- ============================================================================
CREATE OR REPLACE VIEW vw_order_fulfillment_report AS
SELECT o.order_id,
       o.invoice_number,
       o.order_date,
       o.order_status,
       NVL(c.customer_name, 'Guest POS Customer') AS customer_name,
       NVL(c.country_name, 'Unspecified')         AS customer_country,
       p.stock_code,
       p.description                              AS product_description,
       NVL(s.supplier_name, 'Unassigned Vendor')  AS supplier_name,
       oi.quantity,
       oi.unit_price,
       oi.subtotal
FROM   orders o
       INNER JOIN order_items oi ON oi.order_id = o.order_id
       INNER JOIN products p     ON p.product_id = oi.product_id
       LEFT  JOIN customers c    ON c.customer_id = o.customer_id
       LEFT  JOIN suppliers s    ON s.supplier_id = p.supplier_id;

-- ============================================================================
-- VIEW 2 (SUMMARY VIEW — GROUP BY AGGREGATION)
-- Purpose: Monthly revenue, order volume, units sold, and average order value
--          broken down by month and country for executive Power BI dashboards.
-- ============================================================================
CREATE OR REPLACE VIEW vw_monthly_country_sales AS
SELECT TO_CHAR(o.order_date, 'YYYY-MM')           AS sales_month,
       NVL(c.country_name, 'Guest / Unspecified') AS country_name,
       COUNT(DISTINCT o.order_id)                 AS completed_orders,
       SUM(oi.quantity)                           AS total_units_sold,
       ROUND(SUM(oi.subtotal), 2)                 AS gross_revenue,
       ROUND(SUM(oi.subtotal) / NULLIF(COUNT(DISTINCT o.order_id), 0), 2) AS avg_order_value
FROM   orders o
       INNER JOIN order_items oi ON oi.order_id = o.order_id
       LEFT  JOIN customers c    ON c.customer_id = o.customer_id
WHERE  o.order_status = 'COMPLETED'
GROUP BY TO_CHAR(o.order_date, 'YYYY-MM'),
         NVL(c.country_name, 'Guest / Unspecified');

-- ============================================================================
-- VIEW 3 (SUMMARY VIEW — INVENTORY & REORDER HEALTH)
-- Purpose: Aggregates product sales velocity and open reorder quantities to
--          classify each active SKU into CRITICAL, LOW_STOCK, or HEALTHY.
-- ============================================================================
CREATE OR REPLACE VIEW vw_product_reorder_summary AS
SELECT p.product_id,
       p.stock_code,
       p.description,
       NVL(s.supplier_name, 'Unassigned') AS supplier_name,
       p.current_stock_level,
       p.safety_stock,
       p.reorder_level,
       NVL(SUM(CASE WHEN o.order_status = 'COMPLETED' THEN oi.quantity ELSE 0 END), 0) AS lifetime_units_sold,
       CASE
           WHEN p.current_stock_level <= p.safety_stock  THEN 'CRITICAL'
           WHEN p.current_stock_level <= p.reorder_level THEN 'LOW_STOCK'
           ELSE 'HEALTHY'
       END AS stock_health_status
FROM   products p
       LEFT JOIN suppliers s    ON s.supplier_id = p.supplier_id
       LEFT JOIN order_items oi ON oi.product_id = p.product_id
       LEFT JOIN orders o       ON o.order_id = oi.order_id
WHERE  p.is_active = 1
GROUP BY p.product_id, p.stock_code, p.description, s.supplier_name,
         p.current_stock_level, p.safety_stock, p.reorder_level;

-- ============================================================================
-- VIEW 4 (PROTECTED VIEW — WITH READ ONLY)
-- Purpose: Exposes the active retail catalog to POS terminals and BI analysts
--          while strictly blocking INSERT/UPDATE/DELETE operations via the view.
-- ============================================================================
CREATE OR REPLACE VIEW vw_active_catalog_readonly AS
SELECT p.product_id,
       p.stock_code,
       p.description,
       p.unit_price,
       p.current_stock_level,
       p.reorder_level,
       NVL(s.supplier_name, 'Unassigned') AS primary_supplier,
       NVL(s.lead_time_days, 0)           AS supplier_lead_days
FROM   products p
       LEFT JOIN suppliers s ON s.supplier_id = p.supplier_id
WHERE  p.is_active = 1
WITH READ ONLY;

-- ============================================================================
-- VIEW 5 (PROTECTED VIEW — WITH CHECK OPTION)
-- Purpose: Restricts Purchasing Clerks to viewing and editing only PENDING
--          reorder requests; prevents changing status out of PENDING through
--          this view without invoking the formal approval workflow.
-- ============================================================================
CREATE OR REPLACE VIEW vw_pending_reorders_check AS
SELECT reorder_id,
       product_id,
       supplier_id,
       quantity_requested,
       request_date,
       status
FROM   reorder_requests
WHERE  status = 'PENDING'
WITH CHECK OPTION CONSTRAINT ck_vw_pending_reorders;

-- ============================================================================
-- VERIFY VIEWS CREATED & QUERY SAMPLE OUTPUT FROM EACH VIEW
-- ============================================================================
SELECT view_name, read_only
FROM   user_views
WHERE  view_name LIKE 'VW_%'
ORDER BY view_name;

SELECT * FROM vw_order_fulfillment_report FETCH FIRST 5 ROWS ONLY;
SELECT * FROM vw_monthly_country_sales ORDER BY gross_revenue DESC FETCH FIRST 5 ROWS ONLY;
SELECT * FROM vw_product_reorder_summary WHERE stock_health_status IN ('CRITICAL', 'LOW_STOCK') FETCH FIRST 5 ROWS ONLY;
SELECT * FROM vw_active_catalog_readonly FETCH FIRST 5 ROWS ONLY;
SELECT * FROM vw_pending_reorders_check FETCH FIRST 5 ROWS ONLY;
