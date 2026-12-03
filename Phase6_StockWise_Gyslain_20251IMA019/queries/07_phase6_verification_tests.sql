/*
 * Author      : Rugira Gyslain
 * Student ID  : 20251IMA019
 * Group       : B
 * Project     : StockWise Inventory & Retail Management System (TUE_20251IMA019_GYSLAIN_SW_DB)
 * File        : queries/07_phase6_verification_tests.sql
 * Description : Executes all required Phase VI tests for screenshot evidence.
 */

SET SERVEROUTPUT ON SIZE UNLIMITED;
SELECT USER AS current_user, SYS_CONTEXT('USERENV', 'CON_NAME') AS pdb_name, SYSDATE FROM dual;

-- Check exact columns of PRODUCTS and CUSTOMERS before running DML tests
SELECT table_name, column_name, data_type, nullable
FROM user_tab_columns
WHERE table_name IN ('PRODUCTS', 'CUSTOMERS')
ORDER BY table_name, column_id;

-- ============================================================================
-- TEST 1: Weekday INSERT, UPDATE, DELETE are DENIED (uses real weekday SYSDATE)
-- ============================================================================
EXEC pkg_dml_guard.clear_test_date;

-- Replace the placeholder column names below with your exact columns from the query above:
-- INSERT INTO products (...) VALUES (...);
-- UPDATE products SET <col_name> = <col_name> WHERE ROWNUM = 1;
-- DELETE FROM products WHERE ROWNUM = 1;

-- ============================================================================
-- TEST 2: Weekend INSERT is ALLOWED (simulate Saturday, 2026-12-05)
-- ============================================================================
EXEC pkg_dml_guard.set_test_date(DATE '2026-12-05');
-- Run a valid INSERT into PRODUCTS or CUSTOMERS here, then COMMIT (or ROLLBACK after verifying log).

-- ============================================================================
-- TEST 3: Holiday INSERT is DENIED (simulate Saturday, 2026-12-26 = Boxing Day)
--   Because Dec 26, 2026 is a SATURDAY, denial proves the HOLIDAY rule fired, not weekday rule!
-- ============================================================================
EXEC pkg_dml_guard.set_test_date(DATE '2026-12-26');
-- Run the exact same INSERT into PRODUCTS or CUSTOMERS here -> MUST fail with ORA-20001 (Boxing Day)!

-- Always reset test date back to real SYSDATE
EXEC pkg_dml_guard.clear_test_date;

-- ============================================================================
-- TEST 4 & 5: Verify EVERY attempt (ALLOWED & DENIED) is logged with user & clear error
-- ============================================================================
SELECT SYS_CONTEXT('USERENV', 'CON_NAME') AS pdb_name,
       audit_id, db_user, table_name, operation, result,
       TO_CHAR(evaluated_date, 'YYYY-MM-DD DY') AS eval_day, reason
FROM dml_audit_log
ORDER BY audit_id DESC;

-- ============================================================================
-- TEST 6: SQL Injection Attempt (Fails on SAFE procedure, succeeds on VULN demo)
-- ============================================================================
EXEC prc_find_holiday_vuln(''' OR ''1''=''1');
EXEC prc_find_holiday_safe(''' OR ''1''=''1');

-- ============================================================================
-- TEST 7: Unauthorized User Blocked
--   Connect in SQL Developer as SW_VIEWER / Viewer#2026 in TUE_20251IMA019_GYSLAIN_SW_DB and run:
--     SELECT USER, SYS_CONTEXT('USERENV', 'CON_NAME') AS pdb_name FROM dual;
--     SELECT COUNT(*) FROM gyslain_admin.products;          -- SUCCEEDS
--     DELETE FROM gyslain_admin.products WHERE ROWNUM = 1;  -- FAILS: ORA-01031: insufficient privileges
--     SELECT * FROM gyslain_admin.dml_audit_log;            -- FAILS: ORA-00942: table or view does not exist
-- ============================================================================
