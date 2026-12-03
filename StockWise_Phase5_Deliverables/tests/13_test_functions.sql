-- ============================================================================
-- Student Name : Rugira Gyslain
-- Student ID   : 20251IMA019
-- Group        : Group B
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Instructor   : Eric Maniraguha
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder System
-- Phase        : Phase V - PL/SQL Development
-- Script       : tests/13_test_functions.sql
-- Purpose      : Automated Normal, Edge-Case, and Invalid-Input test suite for all 4 Phase V standalone functions
-- ============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;
SET DEFINE OFF;
SHOW CON_NAME;

-- ============================================================================
-- TEST SUITE: STANDALONE FUNCTIONS (Normal, Edge-Case, and Invalid Inputs)
-- All temporary test rows are rolled back cleanly at the end of the block.
-- ============================================================================
DECLARE
    v_sup_id          suppliers.supplier_id%TYPE;
    v_sup_inact_id    suppliers.supplier_id%TYPE;
    v_prod_healthy    products.product_id%TYPE;
    v_prod_boundary   products.product_id%TYPE;
    v_prod_critical   products.product_id%TYPE;
    v_prod_inactive   products.product_id%TYPE;
    v_prod_no_sup     products.product_id%TYPE;
    v_prod_inact_sup  products.product_id%TYPE;

    v_num_res         NUMBER;
    v_str_res         VARCHAR2(100);

    PROCEDURE log_result(p_id VARCHAR2, p_cat VARCHAR2, p_status VARCHAR2, p_detail VARCHAR2) IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE(
            RPAD(p_id, 10) || ' | ' || RPAD(p_cat, 8) || ' | ' ||
            RPAD(p_status, 6) || ' | ' || p_detail
        );
    END;
BEGIN
    DBMS_OUTPUT.PUT_LINE('========================================================================================');
    DBMS_OUTPUT.PUT_LINE('PHASE V FUNCTION TEST SUITE (EXPECTED VS ACTUAL)');
    DBMS_OUTPUT.PUT_LINE('========================================================================================');

    -- Setup isolated test fixtures (rolled back at end)
    INSERT INTO suppliers (supplier_name, contact_email, lead_time_days, is_active)
    VALUES ('Test Active Sup FN', 'test.active.fn@stockwise.test', 7, 1)
    RETURNING supplier_id INTO v_sup_id;

    INSERT INTO suppliers (supplier_name, contact_email, lead_time_days, is_active)
    VALUES ('Test Inactive Sup FN', 'test.inact.fn@stockwise.test', 9, 0)
    RETURNING supplier_id INTO v_sup_inact_id;

    -- Healthy stock (100 > reorder 20)
    INSERT INTO products (supplier_id, stock_code, description, unit_price, current_stock_level, reorder_level, safety_stock, is_active)
    VALUES (v_sup_id, 'TST-FN-HLTH', 'Healthy Stock SKU', 10.00, 100, 20, 10, 1)
    RETURNING product_id INTO v_prod_healthy;

    -- Boundary stock (exactly equal to reorder_level = 20)
    INSERT INTO products (supplier_id, stock_code, description, unit_price, current_stock_level, reorder_level, safety_stock, is_active)
    VALUES (v_sup_id, 'TST-FN-BDRY', 'Boundary Stock SKU', 10.00, 20, 20, 10, 1)
    RETURNING product_id INTO v_prod_boundary;

    -- Critical stock (at safety_stock = 10 -> includes lead-time buffer)
    INSERT INTO products (supplier_id, stock_code, description, unit_price, current_stock_level, reorder_level, safety_stock, is_active)
    VALUES (v_sup_id, 'TST-FN-CRIT', 'Critical Stock SKU', 10.00, 5, 20, 10, 1)
    RETURNING product_id INTO v_prod_critical;

    -- Inactive product
    INSERT INTO products (supplier_id, stock_code, description, unit_price, current_stock_level, reorder_level, safety_stock, is_active)
    VALUES (v_sup_id, 'TST-FN-INAC', 'Inactive SKU', 10.00, 50, 20, 10, 0)
    RETURNING product_id INTO v_prod_inactive;

    -- Product with NULL supplier
    INSERT INTO products (supplier_id, stock_code, description, unit_price, current_stock_level, reorder_level, safety_stock, is_active)
    VALUES (NULL, 'TST-FN-NSUP', 'Unassigned Supplier SKU', 10.00, 50, 20, 10, 1)
    RETURNING product_id INTO v_prod_no_sup;

    -- Product with inactive supplier
    INSERT INTO products (supplier_id, stock_code, description, unit_price, current_stock_level, reorder_level, safety_stock, is_active)
    VALUES (v_sup_inact_id, 'TST-FN-ISUP', 'Inactive Supplier SKU', 10.00, 50, 20, 10, 1)
    RETURNING product_id INTO v_prod_inact_sup;

    -- ------------------------------------------------------------------------
    -- 1. fn_get_config_value tests
    -- ------------------------------------------------------------------------
    v_num_res := fn_get_config_value('REORDER_MULTIPLIER');
    log_result('TC-FN-01', 'NORMAL', CASE WHEN v_num_res = 3 THEN 'PASS' ELSE 'FAIL' END,
               'fn_get_config_value(REORDER_MULTIPLIER) -> Expected=3, Actual=' || v_num_res);

    v_num_res := fn_get_config_value('NON_EXISTENT_KEY', 99);
    log_result('TC-FN-02', 'EDGE', CASE WHEN v_num_res = 99 THEN 'PASS' ELSE 'FAIL' END,
               'fn_get_config_value missing key w/ fallback -> Expected=99, Actual=' || v_num_res);

    BEGIN
        v_num_res := fn_get_config_value('NON_EXISTENT_KEY');
        log_result('TC-FN-03', 'INVALID', 'FAIL', 'Expected ORA-20002 was not raised');
    EXCEPTION
        WHEN OTHERS THEN
            log_result('TC-FN-03', 'INVALID', CASE WHEN SQLCODE = -20002 THEN 'PASS' ELSE 'FAIL' END,
                       'Missing key w/o default -> ' || SQLERRM);
    END;

    -- ------------------------------------------------------------------------
    -- 2. fn_calc_reorder_qty tests
    -- ------------------------------------------------------------------------
    v_num_res := fn_calc_reorder_qty(v_prod_healthy);
    log_result('TC-FN-04', 'NORMAL', CASE WHEN v_num_res = 0 THEN 'PASS' ELSE 'FAIL' END,
               'Healthy SKU (stock 100 > reorder 20) -> Expected=0, Actual=' || v_num_res);

    -- Boundary: stock=20 == reorder=20 => target=20*3=60 => 60-20=40 => GREATEST(50,40)=50
    v_num_res := fn_calc_reorder_qty(v_prod_boundary);
    log_result('TC-FN-05', 'EDGE', CASE WHEN v_num_res = 50 THEN 'PASS' ELSE 'FAIL' END,
               'Boundary SKU (stock=reorder=20, min_qty=50) -> Expected=50, Actual=' || v_num_res);

    -- Critical: stock=5 <= safety=10, lead_time=7 => target=(20*3)+(7*5)=95 => 95-5=90
    v_num_res := fn_calc_reorder_qty(v_prod_critical);
    log_result('TC-FN-06', 'NORMAL', CASE WHEN v_num_res = 90 THEN 'PASS' ELSE 'FAIL' END,
               'Critical SKU w/ lead-time buffer -> Expected=90, Actual=' || v_num_res);

    BEGIN
        v_num_res := fn_calc_reorder_qty(v_prod_inactive);
        log_result('TC-FN-07', 'INVALID', 'FAIL', 'Expected ORA-20013 was not raised');
    EXCEPTION
        WHEN OTHERS THEN
            log_result('TC-FN-07', 'INVALID', CASE WHEN SQLCODE = -20013 THEN 'PASS' ELSE 'FAIL' END,
                       'Inactive SKU reorder calc -> ' || SQLERRM);
    END;

    BEGIN
        v_num_res := fn_calc_reorder_qty(-5);
        log_result('TC-FN-08', 'INVALID', 'FAIL', 'Expected ORA-20011 was not raised');
    EXCEPTION
        WHEN OTHERS THEN
            log_result('TC-FN-08', 'INVALID', CASE WHEN SQLCODE = -20011 THEN 'PASS' ELSE 'FAIL' END,
                       'Negative product_id -> ' || SQLERRM);
    END;

    -- ------------------------------------------------------------------------
    -- 3. fn_validate_stock_availability tests
    -- ------------------------------------------------------------------------
    v_str_res := fn_validate_stock_availability(v_prod_healthy, 40);
    log_result('TC-FN-09', 'NORMAL', CASE WHEN v_str_res = 'AVAILABLE' THEN 'PASS' ELSE 'FAIL' END,
               'Request 40 of 100 -> Expected=AVAILABLE, Actual=' || v_str_res);

    v_str_res := fn_validate_stock_availability(v_prod_healthy, 100);
    log_result('TC-FN-10', 'EDGE', CASE WHEN v_str_res = 'AVAILABLE' THEN 'PASS' ELSE 'FAIL' END,
               'Boundary exact depletion (100 of 100) -> Expected=AVAILABLE, Actual=' || v_str_res);

    v_str_res := fn_validate_stock_availability(v_prod_healthy, 101);
    log_result('TC-FN-11', 'EDGE', CASE WHEN v_str_res = 'INSUFFICIENT_STOCK' THEN 'PASS' ELSE 'FAIL' END,
               'Boundary 1 over stock (101 of 100) -> Expected=INSUFFICIENT_STOCK, Actual=' || v_str_res);

    v_str_res := fn_validate_stock_availability(v_prod_inactive, 5);
    log_result('TC-FN-12', 'EDGE', CASE WHEN v_str_res = 'INACTIVE_PRODUCT' THEN 'PASS' ELSE 'FAIL' END,
               'Inactive product check -> Expected=INACTIVE_PRODUCT, Actual=' || v_str_res);

    v_str_res := fn_validate_stock_availability(99999999, 5);
    log_result('TC-FN-13', 'EDGE', CASE WHEN v_str_res = 'NOT_FOUND' THEN 'PASS' ELSE 'FAIL' END,
               'Missing product check -> Expected=NOT_FOUND, Actual=' || v_str_res);

    BEGIN
        v_str_res := fn_validate_stock_availability(v_prod_healthy, 0);
        log_result('TC-FN-14', 'INVALID', 'FAIL', 'Expected ORA-20022 was not raised');
    EXCEPTION
        WHEN OTHERS THEN
            log_result('TC-FN-14', 'INVALID', CASE WHEN SQLCODE = -20022 THEN 'PASS' ELSE 'FAIL' END,
                       'Zero quantity validation -> ' || SQLERRM);
    END;

    -- ------------------------------------------------------------------------
    -- 4. fn_get_supplier_lead_time tests
    -- ------------------------------------------------------------------------
    v_num_res := fn_get_supplier_lead_time(v_prod_healthy);
    log_result('TC-FN-15', 'NORMAL', CASE WHEN v_num_res = 7 THEN 'PASS' ELSE 'FAIL' END,
               'Active supplier lead time -> Expected=7, Actual=' || v_num_res);

    BEGIN
        v_num_res := fn_get_supplier_lead_time(v_prod_no_sup);
        log_result('TC-FN-16', 'EDGE', 'FAIL', 'Expected ORA-20033 was not raised');
    EXCEPTION
        WHEN OTHERS THEN
            log_result('TC-FN-16', 'EDGE', CASE WHEN SQLCODE = -20033 THEN 'PASS' ELSE 'FAIL' END,
                       'Unassigned supplier -> ' || SQLERRM);
    END;

    BEGIN
        v_num_res := fn_get_supplier_lead_time(v_prod_inact_sup);
        log_result('TC-FN-17', 'INVALID', 'FAIL', 'Expected ORA-20034 was not raised');
    EXCEPTION
        WHEN OTHERS THEN
            log_result('TC-FN-17', 'INVALID', CASE WHEN SQLCODE = -20034 THEN 'PASS' ELSE 'FAIL' END,
                       'Inactive supplier -> ' || SQLERRM);
    END;

    -- Clean rollback so production UCI data remains untouched
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('========================================================================================');
    DBMS_OUTPUT.PUT_LINE('Function test suite complete. All temporary test fixtures rolled back cleanly.');
END;
/

-- Demonstrate calling standalone functions directly inside a real SQL SELECT query
SELECT p.product_id,
       p.stock_code,
       p.current_stock_level,
       p.reorder_level,
       fn_validate_stock_availability(p.product_id, 10) AS can_sell_10,
       fn_calc_reorder_qty(p.product_id)                AS recommended_reorder_qty,
       fn_get_supplier_lead_time(p.product_id)          AS lead_time_days
FROM   products p
WHERE  p.is_active = 1
  AND  p.supplier_id IS NOT NULL
ORDER BY p.current_stock_level ASC
FETCH FIRST 8 ROWS ONLY;
