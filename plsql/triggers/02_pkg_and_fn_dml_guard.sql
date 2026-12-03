/*
 * Author      : Rugira Gyslain
 * Student ID  : 20251IMA019
 * Group       : B
 * Project     : StockWise Inventory & Retail Management System (TUE_20251IMA019_GYSLAIN_SW_DB)
 * File        : plsql/triggers/02_pkg_and_fn_dml_guard.sql
 * Description : Date test-hook package, autonomous audit logger, and weekday/holiday check function.
 */

-- 1. Controlled session date context (production defaults to SYSDATE; admin-only override for tests)
CREATE OR REPLACE PACKAGE pkg_dml_guard AS
    PROCEDURE set_test_date(p_date IN DATE);
    PROCEDURE clear_test_date;
    FUNCTION  get_effective_date RETURN DATE;
END pkg_dml_guard;
/

CREATE OR REPLACE PACKAGE BODY pkg_dml_guard AS
    g_test_date DATE := NULL;

    PROCEDURE set_test_date(p_date IN DATE) IS
    BEGIN
        IF USER <> 'GYSLAIN_ADMIN' THEN
            RAISE_APPLICATION_ERROR(-20090, 'ACCESS DENIED: Only GYSLAIN_ADMIN may set a test date.');
        END IF;
        g_test_date := TRUNC(p_date);
    END set_test_date;

    PROCEDURE clear_test_date IS
    BEGIN
        g_test_date := NULL;
    END clear_test_date;

    FUNCTION get_effective_date RETURN DATE IS
    BEGIN
        RETURN NVL(g_test_date, SYSDATE);
    END get_effective_date;
END pkg_dml_guard;
/

-- 2. Autonomous Audit Logger (persists DENIED rows despite statement/transaction rollback)
CREATE OR REPLACE PROCEDURE prc_log_dml_attempt (
    p_table_name    IN VARCHAR2,
    p_operation     IN VARCHAR2,
    p_result        IN VARCHAR2,
    p_reason        IN VARCHAR2,
    p_eval_date     IN DATE     DEFAULT NULL,
    p_rows_affected IN NUMBER   DEFAULT NULL
) IS
    PRAGMA AUTONOMOUS_TRANSACTION;
BEGIN
    INSERT INTO dml_audit_log (
        db_user,
        os_user,
        session_id,
        action_timestamp,
        evaluated_date,
        table_name,
        operation,
        result,
        rows_affected,
        reason
    ) VALUES (
        USER,
        SYS_CONTEXT('USERENV', 'OS_USER'),
        SYS_CONTEXT('USERENV', 'SESSIONID'),
        SYSTIMESTAMP,
        TRUNC(NVL(p_eval_date, pkg_dml_guard.get_effective_date)),
        UPPER(p_table_name),
        UPPER(p_operation),
        UPPER(p_result),
        p_rows_affected,
        SUBSTR(p_reason, 1, 400)
    );
    COMMIT;
EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;
        RAISE;
END prc_log_dml_attempt;
/

-- 3. Restriction Check Function
--    Returns 'ALLOWED' if permitted, or 'DENIED: <clear explanation>' if blocked.
CREATE OR REPLACE FUNCTION fn_check_dml_restriction (
    p_check_date IN DATE DEFAULT NULL
) RETURN VARCHAR2 IS
    v_eval_date    DATE := TRUNC(NVL(p_check_date, pkg_dml_guard.get_effective_date));
    v_window_start DATE := TRUNC(SYSDATE);
    v_window_end   DATE := ADD_MONTHS(TRUNC(SYSDATE), 1);
    v_day_abbr     VARCHAR2(3);
    v_day_name     VARCHAR2(15);
    v_hol_count    NUMBER := 0;
    v_hol_name     holidays.holiday_name%TYPE;
BEGIN
    -- Check 1: Public holiday within the upcoming month window [TODAY .. ADD_MONTHS(TODAY, 1)]
    SELECT COUNT(*), MAX(holiday_name)
    INTO v_hol_count, v_hol_name
    FROM holidays
    WHERE is_active = 'Y'
      AND TRUNC(holiday_date) = v_eval_date
      AND TRUNC(holiday_date) BETWEEN v_window_start AND v_window_end;

    IF v_hol_count > 0 THEN
        RETURN 'DENIED: Action blocked because ' || TO_CHAR(v_eval_date, 'YYYY-MM-DD')
               || ' is a public holiday (' || v_hol_name || ') in the upcoming month.';
    END IF;

    -- Check 2: Weekday (Monday through Friday), locale-independent
    v_day_abbr := TO_CHAR(v_eval_date, 'DY', 'NLS_DATE_LANGUAGE=ENGLISH');
    v_day_name := TRIM(TO_CHAR(v_eval_date, 'Day', 'NLS_DATE_LANGUAGE=ENGLISH'));

    IF v_day_abbr IN ('MON', 'TUE', 'WED', 'THU', 'FRI') THEN
        RETURN 'DENIED: Action blocked on weekdays (' || v_day_name || ', '
               || TO_CHAR(v_eval_date, 'YYYY-MM-DD')
               || '). Employee DML is only allowed on non-holiday weekends.';
    END IF;

    -- Permitted (Saturday or Sunday, and not an upcoming public holiday)
    RETURN 'ALLOWED';
END fn_check_dml_restriction;
/

-- 4. Shared enforcement helper called by simple triggers
CREATE OR REPLACE PROCEDURE prc_enforce_dml_rule (
    p_table_name IN VARCHAR2,
    p_operation  IN VARCHAR2
) IS
    v_eval_date DATE := pkg_dml_guard.get_effective_date;
    v_status    VARCHAR2(400);
BEGIN
    v_status := fn_check_dml_restriction(v_eval_date);

    IF v_status LIKE 'DENIED%' THEN
        prc_log_dml_attempt(
            p_table_name => p_table_name,
            p_operation  => p_operation,
            p_result     => 'DENIED',
            p_reason     => v_status,
            p_eval_date  => v_eval_date
        );
        RAISE_APPLICATION_ERROR(-20001, '[' || UPPER(p_table_name) || ' - ' || UPPER(p_operation) || '] ' || v_status);
    ELSE
        prc_log_dml_attempt(
            p_table_name => p_table_name,
            p_operation  => p_operation,
            p_result     => 'ALLOWED',
            p_reason     => 'Permitted weekend DML on ' || TO_CHAR(v_eval_date, 'YYYY-MM-DD'),
            p_eval_date  => v_eval_date
        );
    END IF;
END prc_enforce_dml_rule;
/

SHOW ERRORS;
