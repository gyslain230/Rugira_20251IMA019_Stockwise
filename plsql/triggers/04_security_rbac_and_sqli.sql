/*
 * Author      : Rugira Gyslain
 * Student ID  : 20251IMA019
 * Group       : B
 * Project     : StockWise Inventory & Retail Management System (TUE_20251IMA019_GYSLAIN_SW_DB)
 * File        : plsql/triggers/04_security_rbac_and_sqli.sql
 * Description : Implements RBAC least-privilege roles/users and SQL injection demo + defense.
 */

-- ============================================================================
-- PART A: ROLE-BASED ACCESS CONTROL (Run as SYSDBA in TUE_20251IMA019_GYSLAIN_SW_DB)
-- ============================================================================
ALTER SESSION SET CONTAINER = TUE_20251IMA019_GYSLAIN_SW_DB;

CREATE ROLE role_sw_readonly;
CREATE ROLE role_sw_clerk;
CREATE ROLE role_sw_auditor;

CREATE USER sw_viewer IDENTIFIED BY ENV('SW_VIEWER_PASSWORD')
    DEFAULT TABLESPACE users QUOTA 0M ON users;
CREATE USER sw_clerk  IDENTIFIED BY ENV('SW_CLERK_PASSWORD')
    DEFAULT TABLESPACE users QUOTA 5M ON users;
CREATE USER sw_auditor IDENTIFIED BY ENV('SW_AUDITOR_PASSWORD')
    DEFAULT TABLESPACE users QUOTA 0M ON users;
GRANT CREATE SESSION TO sw_viewer, sw_clerk, sw_auditor;
GRANT role_sw_readonly TO sw_viewer;
GRANT role_sw_clerk    TO sw_clerk;
GRANT role_sw_auditor  TO sw_auditor;

-- ============================================================================
-- PART B: OBJECT GRANTS (Run as GYSLAIN_ADMIN)
-- ============================================================================
-- Viewer: strictly read-only on operational tables (NO INSERT/UPDATE/DELETE, NO audit access)
GRANT SELECT ON products  TO role_sw_readonly;
GRANT SELECT ON customers TO role_sw_readonly;
GRANT SELECT ON orders    TO role_sw_readonly;

-- Clerk: SELECT/INSERT/UPDATE on operational tables (NO DELETE, NO HOLIDAYS, NO DML_AUDIT_LOG)
GRANT SELECT, INSERT, UPDATE ON customers        TO role_sw_clerk;
GRANT SELECT, INSERT, UPDATE ON orders           TO role_sw_clerk;
GRANT SELECT, INSERT, UPDATE ON order_items      TO role_sw_clerk;
GRANT SELECT, INSERT, UPDATE ON products         TO role_sw_clerk;
GRANT SELECT, INSERT, UPDATE ON reorder_requests TO role_sw_clerk;

-- Auditor: strictly SELECT on audit & holiday tables (cannot modify logs or business data)
GRANT SELECT ON dml_audit_log       TO role_sw_auditor;
GRANT SELECT ON inventory_audit_log TO role_sw_auditor;
GRANT SELECT ON holidays            TO role_sw_auditor;

-- ============================================================================
-- PART C: SQL INJECTION DEMO (VULNERABLE vs. HARDENED WITH BIND VARIABLES)
--   Run as GYSLAIN_ADMIN. Uses HOLIDAYS so column names are 100% guaranteed.
-- ============================================================================

-- 1. VULNERABLE procedure (concatenates raw user input into dynamic SQL)
CREATE OR REPLACE PROCEDURE prc_find_holiday_vuln (
    p_name_input IN VARCHAR2
) IS
    v_sql   VARCHAR2(1000);
    v_cur   SYS_REFCURSOR;
    v_date  DATE;
    v_name  VARCHAR2(100);
    v_cnt   PLS_INTEGER := 0;
BEGIN
    -- UNSAFE: direct string concatenation enables SQL injection
    v_sql := 'SELECT holiday_date, holiday_name FROM holidays WHERE holiday_name = '''
             || p_name_input || '''';

    OPEN v_cur FOR v_sql;
    LOOP
        FETCH v_cur INTO v_date, v_name;
        EXIT WHEN v_cur%NOTFOUND;
        v_cnt := v_cnt + 1;
        DBMS_OUTPUT.PUT_LINE('[VULN] ' || TO_CHAR(v_date, 'YYYY-MM-DD') || ' - ' || v_name);
    END LOOP;
    CLOSE v_cur;
    DBMS_OUTPUT.PUT_LINE('[VULN] Total rows returned: ' || v_cnt);
END prc_find_holiday_vuln;
/

-- 2. SECURE procedure (bind variables + input allowlist validation)
CREATE OR REPLACE PROCEDURE prc_find_holiday_safe (
    p_name_input IN VARCHAR2
) IS
    v_sql   VARCHAR2(1000);
    v_cur   SYS_REFCURSOR;
    v_date  DATE;
    v_name  VARCHAR2(100);
    v_cnt   PLS_INTEGER := 0;
BEGIN
    -- Defense Layer 1: Reject suspicious SQL metacharacters / length abuse
    IF p_name_input IS NULL OR LENGTH(p_name_input) > 100
       OR REGEXP_LIKE(p_name_input, '(--|;|/\*|\*/|\bOR\b|\bUNION\b)', 'i') THEN
        RAISE_APPLICATION_ERROR(-20050,
            'SECURITY BLOCK: Suspicious SQL injection pattern detected in input.');
    END IF;

    -- Defense Layer 2: Parameterized bind variable (:b_name) treats input strictly as data
    v_sql := 'SELECT holiday_date, holiday_name FROM holidays WHERE holiday_name = :b_name';

    OPEN v_cur FOR v_sql USING p_name_input;
    LOOP
        FETCH v_cur INTO v_date, v_name;
        EXIT WHEN v_cur%NOTFOUND;
        v_cnt := v_cnt + 1;
        DBMS_OUTPUT.PUT_LINE('[SAFE] ' || TO_CHAR(v_date, 'YYYY-MM-DD') || ' - ' || v_name);
    END LOOP;
    CLOSE v_cur;
    DBMS_OUTPUT.PUT_LINE('[SAFE] Total rows returned: ' || v_cnt);
END prc_find_holiday_safe;
/

GRANT EXECUTE ON prc_find_holiday_safe TO role_sw_readonly, role_sw_clerk;
