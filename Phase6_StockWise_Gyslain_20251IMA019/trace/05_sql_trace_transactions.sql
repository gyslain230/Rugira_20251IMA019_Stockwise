/*
 * Author      : Gyslain [Full Name]
 * Student ID  : 20251IMA019
 * Group       : [Group A/B/C/D - Tuesday]
 * Project     : StockWise Inventory & Retail Management System (TUE_20251IMA019_GYSLAIN_SW_DB)
 * File        : trace/05_sql_trace_transactions.sql
 * Description : Traces two contrasting transactions with SQL Trace for TKPROF comparison.
 */

-- Check exact trace directory path on your machine
SELECT value AS trace_dir FROM v$diag_info WHERE name = 'Diag Trace';

-- ============================================================================
-- TRANSACTION 1: Unoptimized (Row-by-row dynamic SQL without bind variables)
-- ============================================================================
ALTER SESSION SET TRACEFILE_IDENTIFIER = 'SW_TX1_UNOPT';
ALTER SESSION SET TIMED_STATISTICS = TRUE;
ALTER SESSION SET SQL_TRACE = TRUE;

DECLARE
    v_cnt NUMBER;
BEGIN
    FOR i IN 1 .. 200 LOOP
        EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM orders WHERE rownum <= ' || i INTO v_cnt;
    END LOOP;
END;
/

ALTER SESSION SET SQL_TRACE = FALSE;

-- ============================================================================
-- TRANSACTION 2: Optimized (Single bind-variable / reusable shared cursor)
--   Disconnect and open a fresh session (or change TRACEFILE_IDENTIFIER) before running.
-- ============================================================================
ALTER SESSION SET TRACEFILE_IDENTIFIER = 'SW_TX2_OPT';
ALTER SESSION SET TIMED_STATISTICS = TRUE;
ALTER SESSION SET SQL_TRACE = TRUE;

DECLARE
    v_cnt NUMBER;
BEGIN
    FOR i IN 1 .. 200 LOOP
        EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM orders WHERE rownum <= :b_lim'
        INTO v_cnt USING i;
    END LOOP;
END;
/

ALTER SESSION SET SQL_TRACE = FALSE;

-- Find your exact .trc filename
SELECT value AS current_trace_file FROM v$diag_info WHERE name = 'Default Trace File';
