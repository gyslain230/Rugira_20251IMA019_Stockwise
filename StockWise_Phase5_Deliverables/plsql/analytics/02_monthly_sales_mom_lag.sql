-- ============================================================================
-- Student Name : Rugira Gyslain
-- Student ID   : 20251IMA019
-- Group        : Group B
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Instructor   : Eric Maniraguha
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder System
-- Phase        : Phase V - PL/SQL Development
-- Script       : plsql/analytics/02_monthly_sales_mom_lag.sql
-- Purpose      : Window Function Analysis 2: Month-over-Month (MoM) revenue comparison using LAG
-- ============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;
SET DEFINE OFF;
SHOW CON_NAME;

-- ============================================================================
-- BUSINESS QUESTION 2:
--   How does completed retail revenue change month-over-month (GBP variance
--   and % growth) across the full operating calendar?
--
-- DECISION ENABLED:
--   Store and Regional Managers spot pre-holiday demand surges (e.g., Sep-Nov)
--   early enough to raise reorder levels ahead of peak season and trim excess
--   stock during post-holiday dips.
-- ============================================================================
WITH monthly_totals AS (
    SELECT TO_CHAR(o.order_date, 'YYYY-MM') AS sales_month,
           COUNT(DISTINCT o.order_id)       AS completed_orders,
           ROUND(SUM(o.total_amount), 2)    AS monthly_revenue_gbp
    FROM   orders o
    WHERE  o.order_status = 'COMPLETED'
    GROUP BY TO_CHAR(o.order_date, 'YYYY-MM')
)
SELECT sales_month,
       completed_orders,
       monthly_revenue_gbp,
       LAG(monthly_revenue_gbp) OVER (ORDER BY sales_month) AS prev_month_revenue_gbp,
       ROUND(
           monthly_revenue_gbp - LAG(monthly_revenue_gbp) OVER (ORDER BY sales_month),
           2
       ) AS mom_variance_gbp,
       ROUND(
           ((monthly_revenue_gbp - LAG(monthly_revenue_gbp) OVER (ORDER BY sales_month))
             / NULLIF(LAG(monthly_revenue_gbp) OVER (ORDER BY sales_month), 0)) * 100,
           2
       ) AS mom_growth_pct
FROM   monthly_totals
ORDER BY sales_month;
