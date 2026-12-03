-- ============================================================================
-- Student Name : Rugira Gyslain
-- Student ID   : 20251IMA019
-- Group        : Group B
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Instructor   : Eric Maniraguha
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder System
-- Phase        : Phase V - PL/SQL Development
-- Script       : plsql/procedures/06_prc_approve_or_fulfill_reorder.sql
-- Purpose      : Procedure advancing reorder requests through PENDING -> APPROVED -> FULFILLED/CANCELLED with IN OUT quantity adjustment
-- ============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;
SET DEFINE OFF;
SHOW CON_NAME;

-- ============================================================================
-- PROCEDURE: prc_approve_or_fulfill_reorder
-- Parameters: IN     (p_reorder_id, p_target_status)
--             IN OUT (p_quantity_adjusted) -- pass positive qty to override on
--                     approval, or NULL to keep existing qty; returns final qty
--             OUT    (p_new_stock_level, p_status_msg)
-- Transaction Policy: Uses SAVEPOINT; caller controls COMMIT/ROLLBACK.
-- ============================================================================
CREATE OR REPLACE PROCEDURE prc_approve_or_fulfill_reorder (
    p_reorder_id        IN     reorder_requests.reorder_id%TYPE,
    p_target_status     IN     reorder_requests.status%TYPE,
    p_quantity_adjusted IN OUT reorder_requests.quantity_requested%TYPE,
    p_new_stock_level   OUT    products.current_stock_level%TYPE,
    p_status_msg        OUT    VARCHAR2
)
IS
    v_req          reorder_requests%ROWTYPE;
    v_target       reorder_requests.status%TYPE;
    v_old_stock    products.current_stock_level%TYPE;
    v_unit_price   products.unit_price%TYPE;
    v_approve_ts   reorder_requests.approved_date%TYPE;

    e_invalid_input      EXCEPTION;
    e_invalid_transition EXCEPTION;
    e_invalid_qty        EXCEPTION;
BEGIN
    p_new_stock_level := NULL;

    IF p_reorder_id IS NULL OR p_target_status IS NULL THEN
        RAISE e_invalid_input;
    END IF;

    v_target := UPPER(TRIM(p_target_status));
    IF v_target NOT IN ('APPROVED', 'FULFILLED', 'CANCELLED') THEN
        RAISE e_invalid_input;
    END IF;

    IF p_quantity_adjusted IS NOT NULL AND p_quantity_adjusted <= 0 THEN
        RAISE e_invalid_qty;
    END IF;

    SAVEPOINT sp_reorder_transition;

    -- Lock requisition row
    SELECT *
    INTO   v_req
    FROM   reorder_requests
    WHERE  reorder_id = p_reorder_id
    FOR UPDATE;

    -- Lock associated product row
    SELECT current_stock_level, unit_price
    INTO   v_old_stock, v_unit_price
    FROM   products
    WHERE  product_id = v_req.product_id
    FOR UPDATE;

    -- Enforce valid workflow transitions
    IF v_target = 'APPROVED' THEN
        IF v_req.status <> 'PENDING' THEN
            RAISE e_invalid_transition;
        END IF;

        p_quantity_adjusted := NVL(p_quantity_adjusted, v_req.quantity_requested);
        v_approve_ts        := GREATEST(SYSTIMESTAMP, v_req.request_date);

        UPDATE reorder_requests
        SET    status             = 'APPROVED',
               quantity_requested = p_quantity_adjusted,
               approved_date      = v_approve_ts
        WHERE  reorder_id = p_reorder_id;

        p_new_stock_level := v_old_stock;
        p_status_msg := 'Reorder ' || p_reorder_id || ' APPROVED for ' || p_quantity_adjusted || ' units.';

    ELSIF v_target = 'FULFILLED' THEN
        IF v_req.status <> 'APPROVED' THEN
            RAISE e_invalid_transition;
        END IF;

        -- Fulfillment receives the approved quantity (or caller-adjusted delivery qty)
        p_quantity_adjusted := NVL(p_quantity_adjusted, v_req.quantity_requested);
        p_new_stock_level   := v_old_stock + p_quantity_adjusted;

        UPDATE reorder_requests
        SET    status             = 'FULFILLED',
               quantity_requested = p_quantity_adjusted
        WHERE  reorder_id = p_reorder_id;

        UPDATE products
        SET    current_stock_level = p_new_stock_level
        WHERE  product_id = v_req.product_id;

        INSERT INTO inventory_audit_log (
            product_id, action_type, old_stock_level, new_stock_level,
            old_unit_price, new_unit_price, changed_by, changed_at
        ) VALUES (
            v_req.product_id, 'RESTOCK_RECEIPT', v_old_stock, p_new_stock_level,
            v_unit_price, v_unit_price, USER, SYSTIMESTAMP
        );

        p_status_msg := 'Reorder ' || p_reorder_id || ' FULFILLED (+' || p_quantity_adjusted ||
                        ' units); product stock increased from ' || v_old_stock || ' to ' || p_new_stock_level || '.';

    ELSIF v_target = 'CANCELLED' THEN
        IF v_req.status NOT IN ('PENDING', 'APPROVED') THEN
            RAISE e_invalid_transition;
        END IF;

        p_quantity_adjusted := v_req.quantity_requested;

        UPDATE reorder_requests
        SET    status = 'CANCELLED'
        WHERE  reorder_id = p_reorder_id;

        p_new_stock_level := v_old_stock;
        p_status_msg := 'Reorder ' || p_reorder_id || ' CANCELLED (no stock change).';
    END IF;

EXCEPTION
    WHEN e_invalid_input THEN
        RAISE_APPLICATION_ERROR(-20111, 'Reorder workflow error: reorder_id and target status (APPROVED/FULFILLED/CANCELLED) are required.');
    WHEN e_invalid_qty THEN
        RAISE_APPLICATION_ERROR(-20112, 'Reorder workflow error: adjusted quantity must be strictly positive.');
    WHEN NO_DATA_FOUND THEN
        ROLLBACK TO sp_reorder_transition;
        RAISE_APPLICATION_ERROR(-20113, 'Reorder workflow error: reorder_id ' || p_reorder_id || ' was not found.');
    WHEN e_invalid_transition THEN
        ROLLBACK TO sp_reorder_transition;
        RAISE_APPLICATION_ERROR(
            -20114,
            'Reorder workflow error: illegal transition from "' || v_req.status || '" to "' || v_target || '".'
        );
    WHEN OTHERS THEN
        ROLLBACK TO sp_reorder_transition;
        RAISE_APPLICATION_ERROR(-20199, 'Unexpected error in prc_approve_or_fulfill_reorder: ' || SQLERRM);
END prc_approve_or_fulfill_reorder;
/

SHOW ERRORS PROCEDURE prc_approve_or_fulfill_reorder;
