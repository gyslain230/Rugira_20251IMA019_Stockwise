-- ============================================================================
-- Student Name : Rugira Gyslain
-- Student ID   : 20251IMA019
-- Group        : Group B
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Instructor   : Eric Maniraguha
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder System
-- Phase        : Phase V - PL/SQL Development
-- Script       : tests/15_test_package_and_transactions.sql
-- Purpose      : Test suite for pkg_stockwise_ops, private subprogram encapsulation, and partial-failure atomic rollback proof
-- ============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;
SET DEFINE OFF;
SHOW CON_NAME;

-- ============================================================================
-- TEST SUITE: PKG_STOCKWISE_OPS + PRIVATE ENCAPSULATION + ROLLBACK PROOF
-- Proves:
--   1. Package functions & procedures work on normal, edge, and invalid inputs.
--   2. Private helper p_write_audit_entry cannot be called externally (PLS-00302).
--   3. A multi-item checkout that fails on Item #2 leaves ORDERS, ORDER_ITEMS,
--      PRODUCTS.current_stock_level, and INVENTORY_AUDIT_LOG 100% unchanged!
-- ============================================================================
DECLARE
    v_sup_id          suppliers.supplier_id%TYPE;
    v_cust_id         customers.customer_id%TYPE;
    v_prod_1          products.product_id%TYPE;
    v_prod_2          products.product_id%TYPE;

    v_prod_ids        pkg_stockwise_ops.t_product_id_tab;
    v_qtys            pkg_stockwise_ops.t_quantity_tab;
    v_order_id        orders.order_id%TYPE;
    v_total_amt       orders.total_amount%TYPE;
    v_msg             VARCHAR2(400);
    v_canc_cnt        PLS_INTEGER;
    v_created_cnt     PLS_INTEGER;
    v_health          VARCHAR2(30);
    v_ltv             orders.total_amount%TYPE;

    -- Before/after snapshots for atomic rollback proof (Testing Question 5)
    v_orders_before   PLS_INTEGER;
    v_items_before    PLS_INTEGER;
    v_audit_before    PLS_INTEGER;
    v_stock1_before   products.current_stock_level%TYPE;
    v_orders_after    PLS_INTEGER;
    v_items_after     PLS_INTEGER;
    v_audit_after     PLS_INTEGER;
    v_stock1_after    products.current_stock_level%TYPE;

    PROCEDURE log_result(p_id VARCHAR2, p_cat VARCHAR2, p_status VARCHAR2, p_detail VARCHAR2) IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE(
            RPAD(p_id, 10) || ' | ' || RPAD(p_cat, 10) || ' | ' ||
            RPAD(p_status, 6) || ' | ' || p_detail
        );
    END;
BEGIN
    DBMS_OUTPUT.PUT_LINE('========================================================================================');
    DBMS_OUTPUT.PUT_LINE('PHASE V PACKAGE, ENCAPSULATION & ATOMIC ROLLBACK TEST SUITE');
    DBMS_OUTPUT.PUT_LINE('========================================================================================');

    -- Isolated test fixtures
    INSERT INTO suppliers (supplier_name, contact_email, lead_time_days, is_active)
    VALUES ('Test Pkg Vendor', 'test.pkg@stockwise.test', 5, 1)
    RETURNING supplier_id INTO v_sup_id;

    SELECT MIN(customer_id) INTO v_cust_id FROM customers;

    INSERT INTO products (supplier_id, stock_code, description, unit_price, current_stock_level, reorder_level, safety_stock, is_active)
    VALUES (v_sup_id, 'TST-PKG-001', 'Checkout Item A (Plenty)', 15.00, 50, 20, 10, 1)
    RETURNING product_id INTO v_prod_1;

    INSERT INTO products (supplier_id, stock_code, description, unit_price, current_stock_level, reorder_level, safety_stock, is_active)
    VALUES (v_sup_id, 'TST-PKG-002', 'Checkout Item B (Scarce)', 25.00, 3, 20, 10, 1)
    RETURNING product_id INTO v_prod_2;

    -- ------------------------------------------------------------------------
    -- 1. Package functions: fn_get_stock_health & fn_calc_customer_ltv
    -- ------------------------------------------------------------------------
    v_health := pkg_stockwise_ops.fn_get_stock_health(v_prod_1);
    log_result('TC-PK-01', 'NORMAL', CASE WHEN v_health = 'HEALTHY' THEN 'PASS' ELSE 'FAIL' END,
               'fn_get_stock_health(stock=50) -> Expected=HEALTHY, Actual=' || v_health);

    v_health := pkg_stockwise_ops.fn_get_stock_health(v_prod_2);
    log_result('TC-PK-02', 'NORMAL', CASE WHEN v_health = 'CRITICAL' THEN 'PASS' ELSE 'FAIL' END,
               'fn_get_stock_health(stock=3<=safety=10) -> Expected=CRITICAL, Actual=' || v_health);

    v_ltv := pkg_stockwise_ops.fn_calc_customer_ltv(v_cust_id);
    log_result('TC-PK-03', 'NORMAL', CASE WHEN v_ltv >= 0 THEN 'PASS' ELSE 'FAIL' END,
               'fn_calc_customer_ltv(cust=' || v_cust_id || ') -> Actual=' || TO_CHAR(v_ltv, 'FM9999990.00') || ' GBP');

    -- ------------------------------------------------------------------------
    -- 2. ATOMIC PARTIAL-FAILURE ROLLBACK PROOF (Testing Question 5)
    --    Cart has 2 items: Item #1 (valid, qty=10 of 50) + Item #2 (INVALID, qty=99 of 3).
    --    Item #1 succeeds inside the loop, then Item #2 fails -> ENTIRE checkout
    --    must roll back to SAVEPOINT sp_checkout_start leaving ZERO changes!
    -- ------------------------------------------------------------------------
    SELECT COUNT(*) INTO v_orders_before FROM orders;
    SELECT COUNT(*) INTO v_items_before  FROM order_items;
    SELECT COUNT(*) INTO v_audit_before  FROM inventory_audit_log;
    SELECT current_stock_level INTO v_stock1_before FROM products WHERE product_id = v_prod_1;

    v_prod_ids(1) := v_prod_1;  v_qtys(1) := 10; -- valid
    v_prod_ids(2) := v_prod_2;  v_qtys(2) := 99; -- exceeds available stock (3)!

    BEGIN
        pkg_stockwise_ops.prc_process_order_checkout(
            p_customer_id    => v_cust_id,
            p_invoice_number => 'TST-RB-FAIL-01',
            p_product_ids    => v_prod_ids,
            p_quantities     => v_qtys,
            p_commit         => 0,
            p_order_id       => v_order_id,
            p_total_amount   => v_total_amt,
            p_status_msg     => v_msg
        );
        log_result('TC-TX-01', 'ROLLBACK', 'FAIL', 'Expected ORA-20203 on Item #2 was not raised');
    EXCEPTION
        WHEN OTHERS THEN
            SELECT COUNT(*) INTO v_orders_after FROM orders;
            SELECT COUNT(*) INTO v_items_after  FROM order_items;
            SELECT COUNT(*) INTO v_audit_after  FROM inventory_audit_log;
            SELECT current_stock_level INTO v_stock1_after FROM products WHERE product_id = v_prod_1;

            IF SQLCODE = -20203
               AND v_orders_before = v_orders_after
               AND v_items_before  = v_items_after
               AND v_audit_before  = v_audit_after
               AND v_stock1_before = v_stock1_after
            THEN
                log_result('TC-TX-01', 'ROLLBACK', 'PASS',
                           'Item #2 failed -> ALL changes rolled back! Orders=' || v_orders_after ||
                           ', Items=' || v_items_after || ', Audit=' || v_audit_after ||
                           ', Item1_Stock unchanged=' || v_stock1_after);
            ELSE
                log_result('TC-TX-01', 'ROLLBACK', 'FAIL',
                           'Partial data leaked! Orders ' || v_orders_before || '->' || v_orders_after ||
                           ', Stock1 ' || v_stock1_before || '->' || v_stock1_after);
            END IF;
    END;

    -- ------------------------------------------------------------------------
    -- 3. Normal Multi-Item Atomic Checkout (both items valid)
    -- ------------------------------------------------------------------------
    v_prod_ids(1) := v_prod_1;  v_qtys(1) := 4; -- 4 * 15.00 = 60.00
    v_prod_ids(2) := v_prod_2;  v_qtys(2) := 2; -- 2 * 25.00 = 50.00 (total = 110.00)

    pkg_stockwise_ops.prc_process_order_checkout(
        p_customer_id    => v_cust_id,
        p_invoice_number => 'TST-CHK-OK-01',
        p_product_ids    => v_prod_ids,
        p_quantities     => v_qtys,
        p_commit         => 0,
        p_order_id       => v_order_id,
        p_total_amount   => v_total_amt,
        p_status_msg     => v_msg
    );
    log_result('TC-PK-04', 'NORMAL',
               CASE WHEN v_total_amt = 110 THEN 'PASS' ELSE 'FAIL' END,
               '2-item atomic checkout -> Expected=110.00, Actual=' || v_total_amt || ' | ' || v_msg);

    -- ------------------------------------------------------------------------
    -- 4. Package Soft-Deactivation (cancels PENDING reorders + logs audit)
    -- ------------------------------------------------------------------------
    pkg_stockwise_ops.prc_deactivate_product(
        p_product_id       => v_prod_2,
        p_commit           => 0,
        p_cancelled_orders => v_canc_cnt,
        p_status_msg       => v_msg
    );
    v_health := pkg_stockwise_ops.fn_get_stock_health(v_prod_2);
    log_result('TC-PK-05', 'NORMAL',
               CASE WHEN v_health = 'INACTIVE' AND v_canc_cnt >= 1 THEN 'PASS' ELSE 'FAIL' END,
               'Deactivate SKU -> health=' || v_health || ', cancelled_reorders=' || v_canc_cnt);

    -- ------------------------------------------------------------------------
    -- 5. Package Replenishment Sweep Wrapper
    -- ------------------------------------------------------------------------
    pkg_stockwise_ops.prc_run_replenishment_sweep(50, 0, v_created_cnt, v_msg);
    log_result('TC-PK-06', 'NORMAL', 'PASS', 'Packaged replenishment sweep -> ' || v_msg);

    -- ------------------------------------------------------------------------
    -- 6. PRIVATE SUBPROGRAM ENCAPSULATION PROOF
    --    Attempting to invoke private helper p_write_audit_entry externally
    --    MUST fail at compile time with PLS-00302.
    -- ------------------------------------------------------------------------
    BEGIN
        EXECUTE IMMEDIATE 'BEGIN pkg_stockwise_ops.p_write_audit_entry(1,''MANUAL_ADJUSTMENT'',0,0,1,1); END;';
        log_result('TC-PK-07', 'ENCAPSULAT', 'FAIL', 'Private subprogram was unexpectedly accessible!');
    EXCEPTION
        WHEN OTHERS THEN
            log_result('TC-PK-07', 'ENCAPSULAT',
                       CASE WHEN INSTR(SQLERRM, 'PLS-00302') > 0 THEN 'PASS' ELSE 'FAIL' END,
                       'External call to private helper blocked -> ' || SUBSTR(SQLERRM, 1, 95));
    END;

    -- Clean rollback so production UCI data remains untouched
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('========================================================================================');
    DBMS_OUTPUT.PUT_LINE('Package & transaction rollback test suite complete. Production data untouched.');
END;
/
