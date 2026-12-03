-- ============================================================================
-- Student Name : Rugira Gyslain
-- Student ID   : 20251IMA019
-- Group        : Group B
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Instructor   : Eric Maniraguha
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder System
-- Phase        : Phase V - PL/SQL Development
-- Script       : plsql/functions/03_fn_validate_stock_availability.sql
-- Purpose      : Validation function checking whether an active SKU has sufficient stock to fulfill a requested quantity
-- ============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;
SET DEFINE OFF;
SHOW CON_NAME;

-- ============================================================================
-- FUNCTION: fn_validate_stock_availability
-- Category: Validation Function (callable from POS checkout SQL & PL/SQL)
-- Purpose : Validates product existence, active status, and on-hand stock
--           against requested quantity before order placement.
-- Returns : 'AVAILABLE', 'INSUFFICIENT_STOCK', 'INACTIVE_PRODUCT', 'NOT_FOUND'
-- ============================================================================
CREATE OR REPLACE FUNCTION fn_validate_stock_availability (
    p_product_id    IN products.product_id%TYPE,
    p_requested_qty IN order_items.quantity%TYPE
) RETURN VARCHAR2
IS
    v_stock_level products.current_stock_level%TYPE;
    v_is_active   products.is_active%TYPE;

    e_invalid_product EXCEPTION;
    e_invalid_qty     EXCEPTION;
BEGIN
    IF p_product_id IS NULL OR p_product_id <= 0 THEN
        RAISE e_invalid_product;
    END IF;

    IF p_requested_qty IS NULL OR p_requested_qty <= 0 THEN
        RAISE e_invalid_qty;
    END IF;

    SELECT current_stock_level, is_active
    INTO   v_stock_level, v_is_active
    FROM   products
    WHERE  product_id = p_product_id;

    IF v_is_active = 0 THEN
        RETURN 'INACTIVE_PRODUCT';
    ELSIF v_stock_level >= p_requested_qty THEN
        RETURN 'AVAILABLE';
    ELSE
        RETURN 'INSUFFICIENT_STOCK';
    END IF;

EXCEPTION
    WHEN e_invalid_product THEN
        RAISE_APPLICATION_ERROR(-20021, 'Stock validation error: product_id must be a positive number.');
    WHEN e_invalid_qty THEN
        RAISE_APPLICATION_ERROR(-20022, 'Stock validation error: requested quantity must be greater than zero.');
    WHEN NO_DATA_FOUND THEN
        RETURN 'NOT_FOUND';
    WHEN OTHERS THEN
        RAISE_APPLICATION_ERROR(-20099, 'Unexpected error in fn_validate_stock_availability: ' || SQLERRM);
END fn_validate_stock_availability;
/

SHOW ERRORS FUNCTION fn_validate_stock_availability;
