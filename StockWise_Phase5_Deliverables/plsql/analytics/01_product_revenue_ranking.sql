-- ============================================================================
-- Student Name : Rugira Gyslain
-- Student ID   : 20251IMA019
-- Group        : Group B
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Instructor   : Eric Maniraguha
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder System
-- Phase        : Phase V - PL/SQL Development
-- Script       : plsql/analytics/01_product_revenue_ranking.sql
-- Purpose      : Window Function Analysis 1: Rank top-selling products within each supplier using ROW_NUMBER, RANK, and DENSE_RANK
-- ============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;
SET DEFINE OFF;
SHOW CON_NAME;

-- ============================================================================
-- BUSINESS QUESTION 1:
--   Which top 3 products generate the highest completed sales revenue for each
--   supplier, and how do ties compare across ROW_NUMBER, RANK, and DENSE_RANK?
--
-- DECISION ENABLED:
--   Purchasing Officers prioritize volume-discount negotiations and protect
--   safety stock buffers on each supplier's top 3 flagship SKUs.
-- ============================================================================
WITH product_sales AS (
    SELECT s.supplier_name,
           p.stock_code,
           p.description,
           SUM(oi.quantity)           AS total_units_sold,
           ROUND(SUM(oi.subtotal), 2) AS total_revenue_gbp
    FROM   order_items oi
           INNER JOIN orders    o ON o.order_id    = oi.order_id
           INNER JOIN products  p ON p.product_id  = oi.product_id
           INNER JOIN suppliers s ON s.supplier_id = p.supplier_id
    WHERE  o.order_status = 'COMPLETED'
    GROUP BY s.supplier_name, p.stock_code, p.description
),
ranked_products AS (
    SELECT supplier_name,
           stock_code,
           description,
           total_units_sold,
           total_revenue_gbp,
           ROW_NUMBER() OVER (PARTITION BY supplier_name ORDER BY total_revenue_gbp DESC, total_units_sold DESC) AS row_num,
           RANK()       OVER (PARTITION BY supplier_name ORDER BY total_revenue_gbp DESC)                        AS revenue_rank,
           DENSE_RANK() OVER (PARTITION BY supplier_name ORDER BY total_revenue_gbp DESC)                        AS dense_rev_rank
    FROM   product_sales
)
SELECT supplier_name,
       row_num,
       revenue_rank,
       dense_rev_rank,
       stock_code,
       description,
       total_units_sold,
       total_revenue_gbp
FROM   ranked_products
WHERE  row_num <= 3
ORDER BY supplier_name, row_num;
