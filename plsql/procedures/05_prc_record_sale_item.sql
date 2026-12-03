-- ============================================================================
-- Student Name : Rugira Gyslain
-- Student ID   : 20251IMA019
-- Group        : Group B
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Instructor   : Eric Maniraguha
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder System
-- Phase        : Phase V - PL/SQL Development
-- Script       : plsql/procedures/05_prc_record_sale_item.sql
-- Purpose      : Procedure recording a sale line item, deducting stock, updating order total, auditing, and auto-raising reorders
-- ============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;
SET DEFINE OFF;
SHOW CON_NAME;

-- ============================================================================
-- PROCEDURE: prc_record_sale_item
-- Parameters: IN (p_order_id, p_product_id, p_quantity)
--             OUT (p_order_item_id, p_new_stock_level, p_reorder_triggered, p_status_msg)
-- Transaction Policy: Uses SAVEPOINT / ROLLBACK TO on failure; intentionally
--                     omits COMMIT so callers can group multiple line items
--                     into a single atomic checkout transaction.
-- ============================================================================
CREATE OR REPLACE PROCEDURE prc_record_sale_item (
    p_order_id          IN  orders.order_id%TYPE,
    p_product_id        IN  products.product_id%TYPE,
    p_quantity          IN  order_items.quantity%TYPE,
    p_order_item_id     OUT order_items.order_item_id%TYPE,
    p_new_stock_level   OUT products.current_stock_level%TYPE,
    p_reorder_triggered OUT VARCHAR2,
    p_status_msg        OUT VARCHAR2
)
IS
    v_order_status   orders.order_status%TYPE;
    v_prod_rec       products%ROWTYPE;
    v_subtotal       order_items.subtotal%TYPE;
    v_pending_cnt    PLS_INTEGER;
    v_reorder_qty    reorder_requests.quantity_requested%TYPE;

    e_invalid_input      EXCEPTION;
    e_order_not_found    EXCEPTION;
    e_order_cancelled    EXCEPTION;
    e_inactive_product   EXCEPTION;
    e_insufficient_stock EXCEPTION;
BEGIN
    p_order_item_id     := NULL;
    p_new_stock_level   := NULL;
    p_reorder_triggered := 'NO';

    IF p_order_id IS NULL OR p_product_id IS NULL OR p_quantity IS NULL OR p_quantity <= 0 THEN
        RAISE e_invalid_input;
    END IF;

    SAVEPOINT sp_before_sale_item;

    -- 1. Lock and verify target order header
    BEGIN
        SELECT order_status
        INTO   v_order_status
        FROM   orders
        WHERE  order_id = p_order_id
        FOR UPDATE;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE e_order_not_found;
    END;

    IF v_order_status = 'CANCELLED' THEN
        RAISE e_order_cancelled;
    END IF;

    -- 2. Lock product row to prevent concurrent overselling race conditions
    SELECT *
    INTO   v_prod_rec
    FROM   products
    WHERE  product_id = p_product_id
    FOR UPDATE;

    IF v_prod_rec.is_active = 0 THEN
        RAISE e_inactive_product;
    END IF;

    IF v_prod_rec.current_stock_level < p_quantity THEN
        RAISE e_insufficient_stock;
    END IF;

    -- 3. Insert line item with exact rounded subtotal
    v_subtotal := ROUND(p_quantity * v_prod_rec.unit_price, 2);

    INSERT INTO order_items (order_id, product_id, quantity, unit_price, subtotal)
    VALUES (p_order_id, p_product_id, p_quantity, v_prod_rec.unit_price, v_subtotal)
    RETURNING order_item_id INTO p_order_item_id;

    -- 4. Deduct inventory balance
    p_new_stock_level := v_prod_rec.current_stock_level - p_quantity;

    UPDATE products
    SET    current_stock_level = p_new_stock_level
    WHERE  product_id = p_product_id;

    -- 5. Reconcile parent order header total
    UPDATE orders
    SET    total_amount = total_amount + v_subtotal
    WHERE  order_id = p_order_id;

    -- 6. Record immutable inventory audit entry
    INSERT INTO inventory_audit_log (
        product_id, action_type, old_stock_level, new_stock_level,
        old_unit_price, new_unit_price, changed_by, changed_at
    ) VALUES (
        p_product_id, 'SALE_DEDUCTION', v_prod_rec.current_stock_level, p_new_stock_level,
        v_prod_rec.unit_price, v_prod_rec.unit_price, USER, SYSTIMESTAMP
    );

    -- 7. Trigger automated reorder if stock crossed threshold and no PENDING request exists
    IF p_new_stock_level <= v_prod_rec.reorder_level AND v_prod_rec.supplier_id IS NOT NULL THEN
        SELECT COUNT(*)
        INTO   v_pending_cnt
        FROM   reorder_requests
        WHERE  product_id = p_product_id
          AND  status = 'PENDING';

        IF v_pending_cnt = 0 THEN
            v_reorder_qty := fn_calc_reorder_qty(p_product_id);
            IF v_reorder_qty > 0 THEN
                INSERT INTO reorder_requests (
                    product_id, supplier_id, quantity_requested, request_date, approved_date, status
                ) VALUES (
                    p_product_id, v_prod_rec.supplier_id, v_reorder_qty, SYSTIMESTAMP, NULL, 'PENDING'
                );
                p_reorder_triggered := 'YES (QTY=' || v_reorder_qty || ')';
            END IF;
        END IF;
    END IF;

    p_status_msg := 'Sale item ' || p_order_item_id || ' recorded; stock updated from ' ||
                    v_prod_rec.current_stock_level || ' to ' || p_new_stock_level || '.';

EXCEPTION
    WHEN e_invalid_input THEN
        RAISE_APPLICATION_ERROR(-20101, 'Sale item rejected: order_id, product_id, and positive quantity are required.');
    WHEN e_order_not_found THEN
        ROLLBACK TO sp_before_sale_item;
        RAISE_APPLICATION_ERROR(-20102, 'Sale item rejected: order_id ' || p_order_id || ' does not exist.');
    WHEN e_order_cancelled THEN
        ROLLBACK TO sp_before_sale_item;
        RAISE_APPLICATION_ERROR(-20103, 'Sale item rejected: cannot add items to CANCELLED order_id ' || p_order_id || '.');
    WHEN NO_DATA_FOUND THEN
        ROLLBACK TO sp_before_sale_item;
        RAISE_APPLICATION_ERROR(-20104, 'Sale item rejected: product_id ' || p_product_id || ' does not exist.');
    WHEN e_inactive_product THEN
        ROLLBACK TO sp_before_sale_item;
        RAISE_APPLICATION_ERROR(-20105, 'Sale item rejected: product_id ' || p_product_id || ' is discontinued (inactive).');
    WHEN e_insufficient_stock THEN
        ROLLBACK TO sp_before_sale_item;
        RAISE_APPLICATION_ERROR(
            -20106,
            'Sale item rejected: insufficient stock for product_id ' || p_product_id ||
            ' (requested=' || p_quantity || ', available=' || v_prod_rec.current_stock_level || ').'
        );
    WHEN DUP_VAL_ON_INDEX THEN
        ROLLBACK TO sp_before_sale_item;
        RAISE_APPLICATION_ERROR(
            -20107,
            'Sale item rejected: product_id ' || p_product_id || ' is already listed on order_id ' || p_order_id || '.'
        );
    WHEN OTHERS THEN
        ROLLBACK TO sp_before_sale_item;
        IF SQLCODE BETWEEN -20999 AND -20000 THEN
            RAISE;
        ELSE
            RAISE_APPLICATION_ERROR(-20199, 'Unexpected error in prc_record_sale_item: ' || SQLERRM);
        END IF;
END prc_record_sale_item;
/

SHOW ERRORS PROCEDURE prc_record_sale_item;
