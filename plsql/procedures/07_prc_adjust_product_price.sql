-- ============================================================================
-- Student Name : Rugira Gyslain
-- Student ID   : 20251IMA019
-- Group        : Group B
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Instructor   : Eric Maniraguha
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder System
-- Phase        : Phase V - PL/SQL Development
-- Script       : plsql/procedures/07_prc_adjust_product_price.sql
-- Purpose      : Procedure updating product unit price with configurable max-swing guardrails and audit logging
-- ============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;
SET DEFINE OFF;
SHOW CON_NAME;

-- ============================================================================
-- PROCEDURE: prc_adjust_product_price
-- Parameters: IN     (p_product_id, p_new_price)
--             IN OUT (p_change_pct) -- if p_new_price IS NULL, applies
--                     p_change_pct (%) to current price; always returns actual
--                     rounded percentage change applied
--             OUT    (p_old_price, p_final_price, p_status_msg)
-- ============================================================================
CREATE OR REPLACE PROCEDURE prc_adjust_product_price (
    p_product_id  IN     products.product_id%TYPE,
    p_new_price   IN     products.unit_price%TYPE DEFAULT NULL,
    p_change_pct  IN OUT NUMBER,
    p_old_price   OUT    products.unit_price%TYPE,
    p_final_price OUT    products.unit_price%TYPE,
    p_status_msg  OUT    VARCHAR2
)
IS
    v_stock_level products.current_stock_level%TYPE;
    v_is_active   products.is_active%TYPE;
    v_max_pct     stockwise_config.config_value%TYPE;
    v_target      products.unit_price%TYPE;
    v_actual_pct  NUMBER(8,2);

    e_invalid_input      EXCEPTION;
    e_inactive_product   EXCEPTION;
    e_non_positive_price EXCEPTION;
    e_swing_exceeded     EXCEPTION;
BEGIN
    p_old_price   := NULL;
    p_final_price := NULL;

    IF p_product_id IS NULL OR (p_new_price IS NULL AND p_change_pct IS NULL) THEN
        RAISE e_invalid_input;
    END IF;

    SAVEPOINT sp_price_adjust;

    SELECT unit_price, current_stock_level, is_active
    INTO   p_old_price, v_stock_level, v_is_active
    FROM   products
    WHERE  product_id = p_product_id
    FOR UPDATE;

    IF v_is_active = 0 THEN
        RAISE e_inactive_product;
    END IF;

    -- Determine target price from direct price OR percentage adjustment
    IF p_new_price IS NOT NULL THEN
        v_target := ROUND(p_new_price, 2);
    ELSE
        v_target := ROUND(p_old_price * (1 + (p_change_pct / 100)), 2);
    END IF;

    IF v_target <= 0 THEN
        RAISE e_non_positive_price;
    END IF;

    -- Validate price swing against dynamic STOCKWISE_CONFIG threshold
    v_max_pct    := fn_get_config_value('MAX_PRICE_CHANGE_PCT', 50);
    v_actual_pct := ROUND(((v_target - p_old_price) / p_old_price) * 100, 2);

    IF ABS(v_actual_pct) > v_max_pct THEN
        RAISE e_swing_exceeded;
    END IF;

    UPDATE products
    SET    unit_price = v_target
    WHERE  product_id = p_product_id;

    INSERT INTO inventory_audit_log (
        product_id, action_type, old_stock_level, new_stock_level,
        old_unit_price, new_unit_price, changed_by, changed_at
    ) VALUES (
        p_product_id, 'PRICE_UPDATE', v_stock_level, v_stock_level,
        p_old_price, v_target, USER, SYSTIMESTAMP
    );

    p_final_price := v_target;
    p_change_pct  := v_actual_pct;
    p_status_msg  := 'Product ' || p_product_id || ' price updated from ' ||
                     TO_CHAR(p_old_price, 'FM999990.00') || ' to ' ||
                     TO_CHAR(v_target, 'FM999990.00') || ' (' || v_actual_pct || '%).';

EXCEPTION
    WHEN e_invalid_input THEN
        RAISE_APPLICATION_ERROR(-20121, 'Price adjustment error: provide product_id and either p_new_price or p_change_pct.');
    WHEN NO_DATA_FOUND THEN
        ROLLBACK TO sp_price_adjust;
        RAISE_APPLICATION_ERROR(-20122, 'Price adjustment error: product_id ' || p_product_id || ' does not exist.');
    WHEN e_inactive_product THEN
        ROLLBACK TO sp_price_adjust;
        RAISE_APPLICATION_ERROR(-20123, 'Price adjustment error: cannot reprice inactive product_id ' || p_product_id || '.');
    WHEN e_non_positive_price THEN
        ROLLBACK TO sp_price_adjust;
        RAISE_APPLICATION_ERROR(-20124, 'Price adjustment error: resulting unit_price must be strictly greater than zero.');
    WHEN e_swing_exceeded THEN
        ROLLBACK TO sp_price_adjust;
        RAISE_APPLICATION_ERROR(
            -20125,
            'Price adjustment blocked: change of ' || v_actual_pct ||
            '% exceeds configured maximum single-step limit (+/-' || v_max_pct || '%).'
        );
    WHEN OTHERS THEN
        ROLLBACK TO sp_price_adjust;
        IF SQLCODE BETWEEN -20999 AND -20000 THEN
            RAISE;
        ELSE
            RAISE_APPLICATION_ERROR(-20199, 'Unexpected error in prc_adjust_product_price: ' || SQLERRM);
        END IF;
END prc_adjust_product_price;
/

SHOW ERRORS PROCEDURE prc_adjust_product_price;
