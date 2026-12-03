-- ============================================================================
-- Student Name : Rugira Gyslain
-- Student ID   : 20251IMA019
-- Group        : Group B
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Instructor   : Eric Maniraguha
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder System
-- Phase        : Phase V - PL/SQL Development
-- Script       : tests/14_test_procedures.sql
-- Purpose      : Automated Normal, Edge-Case, and Invalid-Input test suite for all 4 Phase V standalone procedures
-- ============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;
SET DEFINE OFF;
SHOW CON_NAME;

-- ============================================================================
-- TEST SUITE: STANDALONE PROCEDURES (Normal, Edge-Case, and Invalid Inputs)
-- Tests IN, OUT, and IN OUT parameters, SAVEPOINT recovery, and bulk FORALL.
-- All temporary test transactions are rolled back cleanly at the end.
-- ============================================================================
DECLARE
    v_sup_id          suppliers.supplier_id%TYPE;
    v_prod_id         products.product_id%TYPE;
    v_prod_low_id     products.product_id%TYPE;
    v_order_id        orders.order_id%TYPE;
    v_canc_order_id   orders.order_id%TYPE;
    v_reorder_id      reorder_requests.reorder_id%TYPE;

    v_oi_id           order_items.order_item_id%TYPE;
    v_new_stock       products.current_stock_level%TYPE;
    v_reord_flag      VARCHAR2(100);
    v_msg             VARCHAR2(400);

    v_adj_qty         reorder_requests.quantity_requested%TYPE;
    v_pct             NUMBER;
    v_old_price       products.unit_price%TYPE;
    v_final_price     products.unit_price%TYPE;

    v_scanned         PLS_INTEGER;
    v_created         PLS_INTEGER;
    v_errors          PLS_INTEGER;

    PROCEDURE log_result(p_id VARCHAR2, p_cat VARCHAR2, p_status VARCHAR2, p_detail VARCHAR2) IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE(
            RPAD(p_id, 10) || ' | ' || RPAD(p_cat, 8) || ' | ' ||
            RPAD(p_status, 6) || ' | ' || p_detail
        );
    END;
BEGIN
    DBMS_OUTPUT.PUT_LINE('========================================================================================');
    DBMS_OUTPUT.PUT_LINE('PHASE V PROCEDURE TEST SUITE (EXPECTED VS ACTUAL)');
    DBMS_OUTPUT.PUT_LINE('========================================================================================');

    -- Isolated test fixtures
    INSERT INTO suppliers (supplier_name, contact_email, lead_time_days, is_active)
    VALUES ('Test Proc Vendor', 'test.proc@stockwise.test', 6, 1)
    RETURNING supplier_id INTO v_sup_id;

    INSERT INTO products (supplier_id, stock_code, description, unit_price, current_stock_level, reorder_level, safety_stock, is_active)
    VALUES (v_sup_id, 'TST-PRC-001', 'Procedure Test Lamp', 20.00, 30, 20, 10, 1)
    RETURNING product_id INTO v_prod_id;

    INSERT INTO products (supplier_id, stock_code, description, unit_price, current_stock_level, reorder_level, safety_stock, is_active)
    VALUES (v_sup_id, 'TST-PRC-LOW', 'Bulk Sweep Test Mug', 12.00, 5, 25, 10, 1)
    RETURNING product_id INTO v_prod_low_id;

    INSERT INTO orders (customer_id, invoice_number, total_amount, order_status)
    VALUES (NULL, 'TST-PRC-ORD-01', 0, 'PENDING')
    RETURNING order_id INTO v_order_id;

    INSERT INTO orders (customer_id, invoice_number, total_amount, order_status)
    VALUES (NULL, 'CTST-PRC-ORD-02', 0, 'CANCELLED')
    RETURNING order_id INTO v_canc_order_id;

    -- ------------------------------------------------------------------------
    -- 1. prc_record_sale_item tests (Normal + Auto-Reorder Edge + Invalid)
    -- ------------------------------------------------------------------------
    -- Selling 12 of 30 drops stock to 18 (<= reorder 20) -> auto-triggers PENDING reorder!
    prc_record_sale_item(
        p_order_id          => v_order_id,
        p_product_id        => v_prod_id,
        p_quantity          => 12,
        p_order_item_id     => v_oi_id,
        p_new_stock_level   => v_new_stock,
        p_reorder_triggered => v_reord_flag,
        p_status_msg        => v_msg
    );
    log_result('TC-PR-01', 'NORMAL',
               CASE WHEN v_new_stock = 18 AND v_reord_flag LIKE 'YES%' THEN 'PASS' ELSE 'FAIL' END,
               'Sale 12 units -> stock=' || v_new_stock || ', reorder=' || v_reord_flag);

    -- Invalid: duplicate SKU on same order (ORA-20107)
    BEGIN
        prc_record_sale_item(v_order_id, v_prod_id, 1, v_oi_id, v_new_stock, v_reord_flag, v_msg);
        log_result('TC-PR-02', 'INVALID', 'FAIL', 'Duplicate SKU on order should fail with ORA-20107');
    EXCEPTION
        WHEN OTHERS THEN
            log_result('TC-PR-02', 'INVALID', CASE WHEN SQLCODE = -20107 THEN 'PASS' ELSE 'FAIL' END,
                       'Duplicate SKU -> ' || SQLERRM);
    END;

    -- Invalid: overselling (requesting 999 > 5 available on v_prod_low_id)
    BEGIN
        prc_record_sale_item(v_order_id, v_prod_low_id, 999, v_oi_id, v_new_stock, v_reord_flag, v_msg);
        log_result('TC-PR-03', 'INVALID', 'FAIL', 'Overselling should fail with ORA-20106');
    EXCEPTION
        WHEN OTHERS THEN
            log_result('TC-PR-03', 'INVALID', CASE WHEN SQLCODE = -20106 THEN 'PASS' ELSE 'FAIL' END,
                       'Insufficient stock -> ' || SQLERRM);
    END;

    -- Invalid: adding item to CANCELLED order
    BEGIN
        prc_record_sale_item(v_canc_order_id, v_prod_low_id, 1, v_oi_id, v_new_stock, v_reord_flag, v_msg);
        log_result('TC-PR-04', 'INVALID', 'FAIL', 'Cancelled order should fail with ORA-20103');
    EXCEPTION
        WHEN OTHERS THEN
            log_result('TC-PR-04', 'INVALID', CASE WHEN SQLCODE = -20103 THEN 'PASS' ELSE 'FAIL' END,
                       'Cancelled order -> ' || SQLERRM);
    END;

    -- ------------------------------------------------------------------------
    -- 2. prc_approve_or_fulfill_reorder tests (IN OUT parameter + workflow)
    -- ------------------------------------------------------------------------
    SELECT MAX(reorder_id) INTO v_reorder_id
    FROM   reorder_requests
    WHERE  product_id = v_prod_id AND status = 'PENDING';

    -- Invalid: skipping approval (PENDING -> FULFILLED directly)
    BEGIN
        v_adj_qty := NULL;
        prc_approve_or_fulfill_reorder(v_reorder_id, 'FULFILLED', v_adj_qty, v_new_stock, v_msg);
        log_result('TC-PR-05', 'INVALID', 'FAIL', 'Skipping APPROVED should fail with ORA-20114');
    EXCEPTION
        WHEN OTHERS THEN
            log_result('TC-PR-05', 'INVALID', CASE WHEN SQLCODE = -20114 THEN 'PASS' ELSE 'FAIL' END,
                       'Illegal PENDING->FULFILLED -> ' || SQLERRM);
    END;

    -- Normal: approve and override quantity via IN OUT parameter (e.g., 75 units)
    v_adj_qty := 75;
    prc_approve_or_fulfill_reorder(v_reorder_id, 'APPROVED', v_adj_qty, v_new_stock, v_msg);
    log_result('TC-PR-06', 'NORMAL',
               CASE WHEN v_adj_qty = 75 THEN 'PASS' ELSE 'FAIL' END,
               'Approve w/ IN OUT override=75 -> ' || v_msg);

    -- Normal: fulfill (IN OUT passed as NULL -> keeps approved 75 and adds to stock 18+75=93)
    v_adj_qty := NULL;
    prc_approve_or_fulfill_reorder(v_reorder_id, 'FULFILLED', v_adj_qty, v_new_stock, v_msg);
    log_result('TC-PR-07', 'NORMAL',
               CASE WHEN v_adj_qty = 75 AND v_new_stock = 93 THEN 'PASS' ELSE 'FAIL' END,
               'Fulfill approved reorder -> returned qty=' || v_adj_qty || ', new_stock=' || v_new_stock);

    -- Edge: trying to cancel an already FULFILLED reorder
    BEGIN
        v_adj_qty := NULL;
        prc_approve_or_fulfill_reorder(v_reorder_id, 'CANCELLED', v_adj_qty, v_new_stock, v_msg);
        log_result('TC-PR-08', 'EDGE', 'FAIL', 'Cancelling FULFILLED reorder should fail with ORA-20114');
    EXCEPTION
        WHEN OTHERS THEN
            log_result('TC-PR-08', 'EDGE', CASE WHEN SQLCODE = -20114 THEN 'PASS' ELSE 'FAIL' END,
                       'Cancel FULFILLED reorder -> ' || SQLERRM);
    END;

    -- ------------------------------------------------------------------------
    -- 3. prc_adjust_product_price tests (IN OUT % + boundary guardrail)
    -- ------------------------------------------------------------------------
    -- Normal: percentage increase (+10% on 20.00 => 22.00)
    v_pct := 10;
    prc_adjust_product_price(v_prod_id, NULL, v_pct, v_old_price, v_final_price, v_msg);
    log_result('TC-PR-09', 'NORMAL',
               CASE WHEN v_old_price = 20 AND v_final_price = 22 AND v_pct = 10 THEN 'PASS' ELSE 'FAIL' END,
               '+10% price update -> ' || v_msg);

    -- Edge: exact boundary change (+50% on 22.00 => 33.00, exactly at MAX_PRICE_CHANGE_PCT = 50)
    v_pct := NULL;
    prc_adjust_product_price(v_prod_id, 33.00, v_pct, v_old_price, v_final_price, v_msg);
    log_result('TC-PR-10', 'EDGE',
               CASE WHEN v_final_price = 33 AND v_pct = 50 THEN 'PASS' ELSE 'FAIL' END,
               'Exact boundary +50% -> actual_pct=' || v_pct || '%, new_price=' || v_final_price);

    -- Invalid: exceeds guardrail (+60% > 50% limit)
    BEGIN
        v_pct := 60;
        prc_adjust_product_price(v_prod_id, NULL, v_pct, v_old_price, v_final_price, v_msg);
        log_result('TC-PR-11', 'INVALID', 'FAIL', 'Excessive +60% swing should fail with ORA-20125');
    EXCEPTION
        WHEN OTHERS THEN
            log_result('TC-PR-11', 'INVALID', CASE WHEN SQLCODE = -20125 THEN 'PASS' ELSE 'FAIL' END,
                       'Excessive price jump -> ' || SQLERRM);
    END;

    -- ------------------------------------------------------------------------
    -- 4. prc_bulk_generate_reorders tests (Explicit Cursor + BULK COLLECT + FORALL)
    -- ------------------------------------------------------------------------
    prc_bulk_generate_reorders(
        p_batch_limit   => 25,
        p_commit        => 0,
        p_scanned_count => v_scanned,
        p_created_count => v_created,
        p_error_count   => v_errors,
        p_status_msg    => v_msg
    );
    log_result('TC-PR-12', 'NORMAL',
               CASE WHEN v_created >= 1 AND v_errors = 0 THEN 'PASS' ELSE 'FAIL' END,
               'Bulk cursor + FORALL sweep -> ' || v_msg);

    -- Edge: running sweep a second time immediately creates 0 duplicates!
    prc_bulk_generate_reorders(25, 0, v_scanned, v_created, v_errors, v_msg);
    log_result('TC-PR-13', 'EDGE',
               CASE WHEN v_scanned = 0 AND v_created = 0 THEN 'PASS' ELSE 'FAIL' END,
               'Idempotent re-sweep (0 duplicates) -> ' || v_msg);

    -- Invalid: batch limit <= 0
    BEGIN
        prc_bulk_generate_reorders(0, 0, v_scanned, v_created, v_errors, v_msg);
        log_result('TC-PR-14', 'INVALID', 'FAIL', 'Zero batch limit should fail with ORA-20131');
    EXCEPTION
        WHEN OTHERS THEN
            log_result('TC-PR-14', 'INVALID', CASE WHEN SQLCODE = -20131 THEN 'PASS' ELSE 'FAIL' END,
                       'Zero batch limit -> ' || SQLERRM);
    END;

    -- Clean rollback so production UCI data remains untouched
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('========================================================================================');
    DBMS_OUTPUT.PUT_LINE('Procedure test suite complete. All temporary test transactions rolled back cleanly.');
END;
/
