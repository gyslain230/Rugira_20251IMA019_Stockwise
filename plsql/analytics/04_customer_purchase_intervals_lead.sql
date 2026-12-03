-- ============================================================================
-- Student Name : Rugira Gyslain
-- Student ID   : 20251IMA019
-- Group        : Group B
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Instructor   : Eric Maniraguha
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder System
-- Phase        : Phase V - PL/SQL Development
-- Script       : plsql/analytics/04_customer_purchase_intervals_lead.sql
-- Purpose      : Window Function Analysis 4: Customer repeat-order cadence using LEAD and LAG
-- ============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;
SET DEFINE OFF;
SHOW CON_NAME;

-- ============================================================================
-- BUSINESS QUESTION 4:
--   How many days elapse between consecutive orders for StockWise's highest-
--   value wholesale customers, and how does each order compare to their next
--   order amount?
--
-- DECISION ENABLED:
--   Account Managers detect overdue wholesale buyers (churn risk when days
--   since last order exceed their historical cadence) and trigger outreach.
-- ============================================================================
WITH top_customers AS (
    SELECT customer_id
    FROM   orders
    WHERE  customer_id IS NOT NULL
      AND  order_status = 'COMPLETED'
    GROUP BY customer_id
    HAVING COUNT(*) >= 5
    ORDER BY SUM(total_amount) DESC
    FETCH FIRST 5 ROWS ONLY
),
ordered_txns AS (
    SELECT o.customer_id,
           c.customer_name,
           c.country_name,
           o.invoice_number,
           o.order_date,
           o.total_amount,
           LAG(o.order_date)    OVER (PARTITION BY o.customer_id ORDER BY o.order_date, o.order_id) AS prev_order_date,
           LEAD(o.order_date)   OVER (PARTITION BY o.customer_id ORDER BY o.order_date, o.order_id) AS next_order_date,
           LEAD(o.total_amount) OVER (PARTITION BY o.customer_id ORDER BY o.order_date, o.order_id) AS next_order_amount
    FROM   orders o
           INNER JOIN customers     c  ON c.customer_id  = o.customer_id
           INNER JOIN top_customers tc ON tc.customer_id = o.customer_id
    WHERE  o.order_status = 'COMPLETED'
)
SELECT customer_id,
       customer_name,
       country_name,
       invoice_number,
       TO_CHAR(order_date, 'YYYY-MM-DD') AS order_day,
       total_amount,
       ROUND(CAST(order_date AS DATE) - CAST(prev_order_date AS DATE), 1)      AS days_since_prev_order,
       ROUND(CAST(next_order_date AS DATE) - CAST(order_date AS DATE), 1)      AS days_until_next_order,
       next_order_amount
FROM   ordered_txns
ORDER BY customer_id, order_date
FETCH FIRST 30 ROWS ONLY;
