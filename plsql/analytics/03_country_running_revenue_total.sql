-- ============================================================================
-- Student Name : Rugira Gyslain
-- Student ID   : 20251IMA019
-- Group        : Group B
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Instructor   : Eric Maniraguha
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder System
-- Phase        : Phase V - PL/SQL Development
-- Script       : plsql/analytics/03_country_running_revenue_total.sql
-- Purpose      : Window Function Analysis 3: Cumulative running revenue and 3-month moving average by top markets
-- ============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;
SET DEFINE OFF;
SHOW CON_NAME;

-- ============================================================================
-- BUSINESS QUESTION 3:
--   What is the cumulative (running total) revenue and 3-month moving average
--   for StockWise's top 5 international markets month by month?
--
-- DECISION ENABLED:
--   Finance and Logistics teams track cumulative regional target attainment
--   and smooth single-month wholesale spikes via a 3-month rolling average.
-- ============================================================================
WITH country_monthly AS (
    SELECT c.country_name,
           TO_CHAR(o.order_date, 'YYYY-MM') AS sales_month,
           ROUND(SUM(o.total_amount), 2)    AS monthly_revenue_gbp
    FROM   orders o
           INNER JOIN customers c ON c.customer_id = o.customer_id
    WHERE  o.order_status = 'COMPLETED'
    GROUP BY c.country_name, TO_CHAR(o.order_date, 'YYYY-MM')
),
top_countries AS (
    SELECT country_name
    FROM   country_monthly
    GROUP BY country_name
    ORDER BY SUM(monthly_revenue_gbp) DESC
    FETCH FIRST 5 ROWS ONLY
)
SELECT cm.country_name,
       cm.sales_month,
       cm.monthly_revenue_gbp,
       ROUND(
           SUM(cm.monthly_revenue_gbp) OVER (
               PARTITION BY cm.country_name
               ORDER BY cm.sales_month
               ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
           ),
           2
       ) AS running_total_gbp,
       ROUND(
           AVG(cm.monthly_revenue_gbp) OVER (
               PARTITION BY cm.country_name
               ORDER BY cm.sales_month
               ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
           ),
           2
       ) AS rolling_3mo_avg_gbp
FROM   country_monthly cm
       INNER JOIN top_countries tc ON tc.country_name = cm.country_name
ORDER BY cm.country_name, cm.sales_month;
