-- ============================================================================
-- Student Name : Rugira Gyslain
-- Student ID   : 20251IMA019
-- Group        : Group B
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Instructor   : Eric Maniraguha
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder System
-- Phase        : Phase V - PL/SQL Development
-- Script       : plsql/analytics/05_inventory_value_ntile_abc.sql
-- Purpose      : Window Function Analysis 5: Inventory ABC valuation quartiles and share-of-total using NTILE and SUM OVER
-- ============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;
SET DEFINE OFF;
SHOW CON_NAME;

-- ============================================================================
-- BUSINESS QUESTION 5:
--   Which active SKUs fall into the top inventory valuation quartile (Tier 1)
--   and what cumulative share of total warehouse stock value do they represent?
--
-- DECISION ENABLED:
--   Warehouse Managers allocate daily cycle counts and tighter reorder alerts
--   to Quartile-1 (Class A) SKUs that tie up the largest capital investment.
-- ============================================================================
WITH sku_valuation AS (
    SELECT p.product_id,
           p.stock_code,
           p.description,
           NVL(s.supplier_name, 'Unassigned')                     AS supplier_name,
           p.current_stock_level,
           p.unit_price,
           ROUND(p.current_stock_level * p.unit_price, 2)         AS stock_value_gbp
    FROM   products p
           LEFT JOIN suppliers s ON s.supplier_id = p.supplier_id
    WHERE  p.is_active = 1
),
tiered_skus AS (
    SELECT stock_code,
           description,
           supplier_name,
           current_stock_level,
           unit_price,
           stock_value_gbp,
           NTILE(4) OVER (ORDER BY stock_value_gbp DESC)          AS value_quartile,
           ROUND(
               (stock_value_gbp / NULLIF(SUM(stock_value_gbp) OVER (), 0)) * 100,
               4
           )                                                      AS pct_of_total_inventory,
           ROUND(
               (SUM(stock_value_gbp) OVER (ORDER BY stock_value_gbp DESC ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
                / NULLIF(SUM(stock_value_gbp) OVER (), 0)) * 100,
               2
           )                                                      AS cumulative_value_pct
    FROM   sku_valuation
)
SELECT value_quartile,
       stock_code,
       description,
       supplier_name,
       current_stock_level,
       unit_price,
       stock_value_gbp,
       pct_of_total_inventory,
       cumulative_value_pct
FROM   tiered_skus
ORDER BY stock_value_gbp DESC
FETCH FIRST 25 ROWS ONLY;
