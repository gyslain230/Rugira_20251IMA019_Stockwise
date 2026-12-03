-- ============================================================================
-- Student Name : Rugira Gyslain
-- Student ID   : 20251IMA019
-- Group        : Group B
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Instructor   : Eric Maniraguha
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder System
-- Phase        : Phase V - PL/SQL Development
-- Script       : plsql/packages/10_pkg_stockwise_ops_body.sql
-- Purpose      : Package body implementing StockWise operations plus private audit and duplicate-reorder helpers
-- ============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;
SET DEFINE OFF;
SHOW CON_NAME;

-- ============================================================================
-- PACKAGE BODY: pkg_stockwise_ops
-- Private Subprograms (hidden from external callers):
--   1. p_write_audit_entry  -- Standardized immutable insert into INVENTORY_AUDIT_LOG
--   2. f_has_pending_reorder -- Prevents duplicate PENDING requisitions per SKU
-- ============================================================================
CREATE OR REPLACE PACKAGE BODY pkg_stockwise_ops IS

    -- ========================================================================
    -- PRIVATE HELPER 1: p_write_audit_entry
    -- Hidden from external callers so no application or user can forge raw
    -- audit rows outside legitimate inventory state transitions.
    -- ========================================================================
    PROCEDURE p_write_audit_entry (
        p_product_id    IN inventory_audit_log.product_id%TYPE,
        p_action_type   IN inventory_audit_log.action_type%TYPE,
        p_old_stock     IN inventory_audit_log.old_stock_level%TYPE,
        p_new_stock     IN inventory_audit_log.new_stock_level%TYPE,
        p_old_price     IN inventory_audit_log.old_unit_price%TYPE,
        p_new_price     IN inventory_audit_log.new_unit_price%TYPE
    ) IS
    BEGIN
        INSERT INTO inventory_audit_log (
            product_id, action_type, old_stock_level, new_stock_level,
            old_unit_price, new_unit_price, changed_by, changed_at
        ) VALUES (
            p_product_id, p_action_type, p_old_stock, p_new_stock,
            p_old_price, p_new_price, USER, SYSTIMESTAMP
        );
    END p_write_audit_entry;

    -- ========================================================================
    -- PRIVATE HELPER 2: f_has_pending_reorder
    -- Internal guard checking whether a SKU already has an open PENDING order.
    -- ========================================================================
    FUNCTION f_has_pending_reorder (
        p_product_id IN products.product_id%TYPE
    ) RETURN BOOLEAN IS
        v_cnt PLS_INTEGER;
    BEGIN
        SELECT COUNT(*)
        INTO   v_cnt
        FROM   reorder_requests
        WHERE  product_id = p_product_id
          AND  status = c_status_pending;

        RETURN (v_cnt > 0);
    END f_has_pending_reorder;

    -- ========================================================================
    -- PUBLIC FUNCTION 1: fn_get_stock_health
    -- ========================================================================
    FUNCTION fn_get_stock_health (
        p_product_id IN products.product_id%TYPE
    ) RETURN VARCHAR2
    IS
        v_stock   products.current_stock_level%TYPE;
        v_safety  products.safety_stock%TYPE;
        v_reorder products.reorder_level%TYPE;
        v_active  products.is_active%TYPE;
        e_bad_id  EXCEPTION;
    BEGIN
        IF p_product_id IS NULL OR p_product_id <= 0 THEN
            RAISE e_bad_id;
        END IF;

        SELECT current_stock_level, safety_stock, reorder_level, is_active
        INTO   v_stock, v_safety, v_reorder, v_active
        FROM   products
        WHERE  product_id = p_product_id;

        IF v_active = 0 THEN
            RETURN 'INACTIVE';
        ELSIF v_stock <= v_safety THEN
            RETURN 'CRITICAL';
        ELSIF v_stock <= v_reorder THEN
            RETURN 'LOW_STOCK';
        ELSE
            RETURN 'HEALTHY';
        END IF;

    EXCEPTION
        WHEN e_bad_id THEN
            RAISE_APPLICATION_ERROR(-20211, 'Stock health error: product_id must be a positive number.');
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20212, 'Stock health error: product_id ' || p_product_id || ' was not found.');
        WHEN OTHERS THEN
            RAISE_APPLICATION_ERROR(-20299, 'Unexpected error in pkg_stockwise_ops.fn_get_stock_health: ' || SQLERRM);
    END fn_get_stock_health;

    -- ========================================================================
    -- PUBLIC FUNCTION 2: fn_calc_customer_ltv
    -- ========================================================================
    FUNCTION fn_calc_customer_ltv (
        p_customer_id IN customers.customer_id%TYPE
    ) RETURN orders.total_amount%TYPE
    IS
        v_exists PLS_INTEGER;
        v_ltv    orders.total_amount%TYPE;
        e_bad_id EXCEPTION;
        e_no_cust EXCEPTION;
    BEGIN
        IF p_customer_id IS NULL OR p_customer_id <= 0 THEN
            RAISE e_bad_id;
        END IF;

        SELECT COUNT(*) INTO v_exists FROM customers WHERE customer_id = p_customer_id;
        IF v_exists = 0 THEN
            RAISE e_no_cust;
        END IF;

        SELECT NVL(ROUND(SUM(total_amount), 2), 0)
        INTO   v_ltv
        FROM   orders
        WHERE  customer_id = p_customer_id
          AND  order_status = c_status_completed;

        RETURN v_ltv;

    EXCEPTION
        WHEN e_bad_id THEN
            RAISE_APPLICATION_ERROR(-20221, 'Customer LTV error: customer_id must be a positive number.');
        WHEN e_no_cust THEN
            RAISE_APPLICATION_ERROR(-20222, 'Customer LTV error: customer_id ' || p_customer_id || ' does not exist.');
        WHEN OTHERS THEN
            RAISE_APPLICATION_ERROR(-20299, 'Unexpected error in pkg_stockwise_ops.fn_calc_customer_ltv: ' || SQLERRM);
    END fn_calc_customer_ltv;

    -- ========================================================================
    -- PUBLIC PROCEDURE 1: prc_process_order_checkout
    -- Atomic all-or-nothing multi-line POS checkout:
    --   If line #2 fails (e.g., insufficient stock), SAVEPOINT rollback undoes
    --   the order header, line #1, stock deduction #1, and audit log #1!
    -- ========================================================================
    PROCEDURE prc_process_order_checkout (
        p_customer_id    IN  orders.customer_id%TYPE,
        p_invoice_number IN  orders.invoice_number%TYPE,
        p_product_ids    IN  t_product_id_tab,
        p_quantities     IN  t_quantity_tab,
        p_commit         IN  NUMBER DEFAULT 1,
        p_order_id       OUT orders.order_id%TYPE,
        p_total_amount   OUT orders.total_amount%TYPE,
        p_status_msg     OUT VARCHAR2
    )
    IS
        v_prod_rec    products%ROWTYPE;
        v_subtotal    order_items.subtotal%TYPE;
        v_new_stock   products.current_stock_level%TYPE;
        v_reorder_qty reorder_requests.quantity_requested%TYPE;
        v_cust_cnt    PLS_INTEGER;
        v_running_tot orders.total_amount%TYPE := 0;

        e_bad_invoice  EXCEPTION;
        e_no_customer  EXCEPTION;
        e_bad_qty      EXCEPTION;
        e_inactive_sku EXCEPTION;
    BEGIN
        p_order_id     := NULL;
        p_total_amount := 0;

        IF p_invoice_number IS NULL OR TRIM(p_invoice_number) IS NULL THEN
            RAISE e_bad_invoice;
        END IF;

        IF p_product_ids.COUNT = 0 THEN
            RAISE e_empty_cart;
        END IF;

        IF p_product_ids.COUNT <> p_quantities.COUNT THEN
            RAISE e_array_mismatch;
        END IF;

        SAVEPOINT sp_checkout_start;

        IF p_customer_id IS NOT NULL THEN
            SELECT COUNT(*) INTO v_cust_cnt FROM customers WHERE customer_id = p_customer_id;
            IF v_cust_cnt = 0 THEN
                RAISE e_no_customer;
            END IF;
        END IF;

        -- 1. Create parent order header
        INSERT INTO orders (customer_id, invoice_number, order_date, total_amount, order_status)
        VALUES (p_customer_id, UPPER(TRIM(p_invoice_number)), SYSTIMESTAMP, 0, c_status_pending)
        RETURNING order_id INTO p_order_id;

        -- 2. Process every line item atomically
        FOR i IN 1 .. p_product_ids.COUNT LOOP
            IF p_quantities(i) IS NULL OR p_quantities(i) <= 0 THEN
                RAISE e_bad_qty;
            END IF;

            SELECT *
            INTO   v_prod_rec
            FROM   products
            WHERE  product_id = p_product_ids(i)
            FOR UPDATE;

            IF v_prod_rec.is_active = 0 THEN
                RAISE e_inactive_sku;
            END IF;

            IF v_prod_rec.current_stock_level < p_quantities(i) THEN
                RAISE_APPLICATION_ERROR(
                    -20203,
                    'Checkout rolled back: insufficient stock on item #' || i ||
                    ' (product_id=' || p_product_ids(i) || ', requested=' || p_quantities(i) ||
                    ', available=' || v_prod_rec.current_stock_level || ').'
                );
            END IF;

            v_subtotal    := ROUND(p_quantities(i) * v_prod_rec.unit_price, 2);
            v_new_stock   := v_prod_rec.current_stock_level - p_quantities(i);
            v_running_tot := v_running_tot + v_subtotal;

            INSERT INTO order_items (order_id, product_id, quantity, unit_price, subtotal)
            VALUES (p_order_id, p_product_ids(i), p_quantities(i), v_prod_rec.unit_price, v_subtotal);

            UPDATE products
            SET    current_stock_level = v_new_stock
            WHERE  product_id = p_product_ids(i);

            -- Private helper writes standardized audit trail
            p_write_audit_entry(
                p_product_id  => p_product_ids(i),
                p_action_type => c_action_sale,
                p_old_stock   => v_prod_rec.current_stock_level,
                p_new_stock   => v_new_stock,
                p_old_price   => v_prod_rec.unit_price,
                p_new_price   => v_prod_rec.unit_price
            );

            -- Private helper prevents duplicate PENDING reorder alerts
            IF v_new_stock <= v_prod_rec.reorder_level
               AND v_prod_rec.supplier_id IS NOT NULL
               AND NOT f_has_pending_reorder(p_product_ids(i))
            THEN
                v_reorder_qty := fn_calc_reorder_qty(p_product_ids(i));
                IF v_reorder_qty > 0 THEN
                    INSERT INTO reorder_requests (
                        product_id, supplier_id, quantity_requested, request_date, approved_date, status
                    ) VALUES (
                        p_product_ids(i), v_prod_rec.supplier_id, v_reorder_qty, SYSTIMESTAMP, NULL, c_status_pending
                    );
                END IF;
            END IF;
        END LOOP;

        -- 3. Finalize parent order total and COMPLETED status
        UPDATE orders
        SET    total_amount = v_running_tot,
               order_status = c_status_completed
        WHERE  order_id = p_order_id;

        p_total_amount := v_running_tot;

        IF p_commit = 1 THEN
            COMMIT;
        END IF;

        p_status_msg := 'Checkout complete: order_id=' || p_order_id ||
                        ' (' || p_product_ids.COUNT || ' items, total=' ||
                        TO_CHAR(p_total_amount, 'FM999990.00') || ' GBP).';

    EXCEPTION
        WHEN e_bad_invoice THEN
            RAISE_APPLICATION_ERROR(-20204, 'Checkout rejected: invoice_number cannot be NULL or blank.');
        WHEN e_empty_cart THEN
            RAISE_APPLICATION_ERROR(-20201, 'Checkout rejected: cart must contain at least one product.');
        WHEN e_array_mismatch THEN
            RAISE_APPLICATION_ERROR(-20202, 'Checkout rejected: product_ids and quantities arrays must have the same length.');
        WHEN e_no_customer THEN
            RAISE_APPLICATION_ERROR(-20205, 'Checkout rejected: customer_id ' || p_customer_id || ' does not exist.');
        WHEN e_bad_qty THEN
            ROLLBACK TO sp_checkout_start;
            RAISE_APPLICATION_ERROR(-20206, 'Checkout rolled back: every line item must have a positive quantity.');
        WHEN e_inactive_sku THEN
            ROLLBACK TO sp_checkout_start;
            RAISE_APPLICATION_ERROR(-20207, 'Checkout rolled back: one or more products in the cart are inactive.');
        WHEN NO_DATA_FOUND THEN
            ROLLBACK TO sp_checkout_start;
            RAISE_APPLICATION_ERROR(-20208, 'Checkout rolled back: one or more product_ids in the cart do not exist.');
        WHEN DUP_VAL_ON_INDEX THEN
            ROLLBACK TO sp_checkout_start;
            RAISE_APPLICATION_ERROR(-20209, 'Checkout rolled back: duplicate invoice number or duplicate SKU line in cart.');
        WHEN OTHERS THEN
            ROLLBACK TO sp_checkout_start;
            IF SQLCODE BETWEEN -20999 AND -20000 THEN
                RAISE;
            ELSE
                RAISE_APPLICATION_ERROR(-20299, 'Unexpected error in pkg_stockwise_ops.prc_process_order_checkout: ' || SQLERRM);
            END IF;
    END prc_process_order_checkout;

    -- ========================================================================
    -- PUBLIC PROCEDURE 2: prc_deactivate_product
    -- Soft-deletes a product, cancels open PENDING reorders, and logs audit row
    -- ========================================================================
    PROCEDURE prc_deactivate_product (
        p_product_id       IN  products.product_id%TYPE,
        p_commit           IN  NUMBER DEFAULT 0,
        p_cancelled_orders OUT PLS_INTEGER,
        p_status_msg       OUT VARCHAR2
    )
    IS
        v_prod_rec       products%ROWTYPE;
        e_already_inact  EXCEPTION;
    BEGIN
        p_cancelled_orders := 0;

        SAVEPOINT sp_deactivate_prod;

        SELECT *
        INTO   v_prod_rec
        FROM   products
        WHERE  product_id = p_product_id
        FOR UPDATE;

        IF v_prod_rec.is_active = 0 THEN
            RAISE e_already_inact;
        END IF;

        UPDATE products
        SET    is_active = 0
        WHERE  product_id = p_product_id;

        IF f_has_pending_reorder(p_product_id) THEN
            UPDATE reorder_requests
            SET    status = c_status_cancelled
            WHERE  product_id = p_product_id
              AND  status = c_status_pending;
            p_cancelled_orders := SQL%ROWCOUNT;
        END IF;

        p_write_audit_entry(
            p_product_id  => p_product_id,
            p_action_type => c_action_manual,
            p_old_stock   => v_prod_rec.current_stock_level,
            p_new_stock   => v_prod_rec.current_stock_level,
            p_old_price   => v_prod_rec.unit_price,
            p_new_price   => v_prod_rec.unit_price
        );

        IF p_commit = 1 THEN
            COMMIT;
        END IF;

        p_status_msg := 'Product ' || p_product_id || ' soft-deactivated; ' ||
                        p_cancelled_orders || ' pending reorder(s) cancelled.';

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            ROLLBACK TO sp_deactivate_prod;
            RAISE_APPLICATION_ERROR(-20231, 'Deactivation error: product_id ' || p_product_id || ' does not exist.');
        WHEN e_already_inact THEN
            ROLLBACK TO sp_deactivate_prod;
            RAISE_APPLICATION_ERROR(-20232, 'Deactivation error: product_id ' || p_product_id || ' is already inactive.');
        WHEN OTHERS THEN
            ROLLBACK TO sp_deactivate_prod;
            RAISE_APPLICATION_ERROR(-20299, 'Unexpected error in pkg_stockwise_ops.prc_deactivate_product: ' || SQLERRM);
    END prc_deactivate_product;

    -- ========================================================================
    -- PUBLIC PROCEDURE 3: prc_run_replenishment_sweep
    -- Delegates to bulk explicit-cursor engine inside cohesive package API
    -- ========================================================================
    PROCEDURE prc_run_replenishment_sweep (
        p_batch_limit   IN  PLS_INTEGER DEFAULT NULL,
        p_commit        IN  NUMBER      DEFAULT 0,
        p_created_count OUT PLS_INTEGER,
        p_status_msg    OUT VARCHAR2
    )
    IS
        v_scanned PLS_INTEGER;
        v_errors  PLS_INTEGER;
    BEGIN
        prc_bulk_generate_reorders(
            p_batch_limit   => p_batch_limit,
            p_commit        => p_commit,
            p_scanned_count => v_scanned,
            p_created_count => p_created_count,
            p_error_count   => v_errors,
            p_status_msg    => p_status_msg
        );
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE BETWEEN -20999 AND -20000 THEN
                RAISE;
            ELSE
                RAISE_APPLICATION_ERROR(-20299, 'Unexpected error in pkg_stockwise_ops.prc_run_replenishment_sweep: ' || SQLERRM);
            END IF;
    END prc_run_replenishment_sweep;

END pkg_stockwise_ops;
/

SHOW ERRORS PACKAGE BODY pkg_stockwise_ops;
