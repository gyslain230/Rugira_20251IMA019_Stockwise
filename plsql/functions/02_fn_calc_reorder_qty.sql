-- ============================================================================
-- Student Name : Rugira Gyslain
-- Student ID   : 20251IMA019
-- Group        : Group B
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Instructor   : Eric Maniraguha
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder System
-- Phase        : Phase V - PL/SQL Development
-- Script       : plsql/functions/02_fn_calc_reorder_qty.sql
-- Purpose      : Calculation function computing optimal replenishment quantity from stock thresholds and supplier lead time
-- ============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;
SET DEFINE OFF;
SHOW CON_NAME;

-- ============================================================================
-- FUNCTION: fn_calc_reorder_qty
-- Category: Calculation Function (callable from SQL and PL/SQL)
-- Purpose : Computes how many units StockWise should order for a product when
--           current_stock_level <= reorder_level, incorporating supplier
--           lead_time_days and dynamic thresholds from STOCKWISE_CONFIG.
--           Returns 0 if the product currently has healthy stock.
-- ============================================================================
CREATE OR REPLACE FUNCTION fn_calc_reorder_qty (
    p_product_id IN products.product_id%TYPE
) RETURN reorder_requests.quantity_requested%TYPE
IS
    v_stock_level   products.current_stock_level%TYPE;
    v_reorder_level products.reorder_level%TYPE;
    v_safety_stock  products.safety_stock%TYPE;
    v_is_active     products.is_active%TYPE;
    v_lead_time     suppliers.lead_time_days%TYPE;

    v_multiplier    stockwise_config.config_value%TYPE;
    v_min_qty       stockwise_config.config_value%TYPE;
    v_lead_weight   stockwise_config.config_value%TYPE;
    v_target_stock  NUMBER;
    v_calc_qty      reorder_requests.quantity_requested%TYPE;

    e_invalid_id       EXCEPTION;
    e_inactive_product EXCEPTION;
BEGIN
    IF p_product_id IS NULL OR p_product_id <= 0 THEN
        RAISE e_invalid_id;
    END IF;

    SELECT p.current_stock_level,
           p.reorder_level,
           p.safety_stock,
           p.is_active,
           NVL(s.lead_time_days, 5)
    INTO   v_stock_level,
           v_reorder_level,
           v_safety_stock,
           v_is_active,
           v_lead_time
    FROM   products p
           LEFT JOIN suppliers s ON s.supplier_id = p.supplier_id
    WHERE  p.product_id = p_product_id;

    IF v_is_active = 0 THEN
        RAISE e_inactive_product;
    END IF;

    -- Healthy stock: no replenishment required
    IF v_stock_level > v_reorder_level THEN
        RETURN 0;
    END IF;

    -- Pull dynamic parameters from STOCKWISE_CONFIG (zero hardcoded thresholds)
    v_multiplier  := fn_get_config_value('REORDER_MULTIPLIER', 3);
    v_min_qty     := fn_get_config_value('MIN_REORDER_QTY', 50);
    v_lead_weight := fn_get_config_value('LEAD_TIME_WEIGHT_UNITS', 5);

    -- Add lead-time buffer if product has already dipped to or below safety stock
    v_target_stock := (v_reorder_level * v_multiplier)
                      + CASE WHEN v_stock_level <= v_safety_stock
                             THEN v_lead_time * v_lead_weight
                             ELSE 0
                        END;

    v_calc_qty := GREATEST(TRUNC(v_min_qty), CEIL(v_target_stock - v_stock_level));
    RETURN v_calc_qty;

EXCEPTION
    WHEN e_invalid_id THEN
        RAISE_APPLICATION_ERROR(-20011, 'Reorder calculation error: product_id must be a positive number.');
    WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20012, 'Reorder calculation error: product_id ' || p_product_id || ' does not exist.');
    WHEN e_inactive_product THEN
        RAISE_APPLICATION_ERROR(-20013, 'Reorder calculation error: product_id ' || p_product_id || ' is inactive (discontinued).');
    WHEN OTHERS THEN
        IF SQLCODE BETWEEN -20999 AND -20000 THEN
            RAISE;
        ELSE
            RAISE_APPLICATION_ERROR(-20099, 'Unexpected error in fn_calc_reorder_qty: ' || SQLERRM);
        END IF;
END fn_calc_reorder_qty;
/

SHOW ERRORS FUNCTION fn_calc_reorder_qty;
