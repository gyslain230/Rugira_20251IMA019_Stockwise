-- ============================================================================
-- Student Name : Rugira Gyslain
-- Student ID   : 20251IMA019
-- Group        : Group B
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Instructor   : Eric Maniraguha
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder System
-- Phase        : Phase V - PL/SQL Development
-- Script       : plsql/functions/04_fn_get_supplier_lead_time.sql
-- Purpose      : Lookup function returning the assigned active supplier lead time in days for a given product
-- ============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;
SET DEFINE OFF;
SHOW CON_NAME;

-- ============================================================================
-- FUNCTION: fn_get_supplier_lead_time
-- Category: Lookup Function (callable from SQL reports and replenishment logic)
-- Purpose : Looks up the expected delivery window (lead_time_days) for the
--           primary supplier assigned to a product, guarding against unassigned
--           or inactive vendors.
-- ============================================================================
CREATE OR REPLACE FUNCTION fn_get_supplier_lead_time (
    p_product_id IN products.product_id%TYPE
) RETURN suppliers.lead_time_days%TYPE
IS
    v_supplier_id    products.supplier_id%TYPE;
    v_lead_time_days suppliers.lead_time_days%TYPE;
    v_sup_active     suppliers.is_active%TYPE;

    e_invalid_product   EXCEPTION;
    e_no_supplier       EXCEPTION;
    e_inactive_supplier EXCEPTION;
BEGIN
    IF p_product_id IS NULL OR p_product_id <= 0 THEN
        RAISE e_invalid_product;
    END IF;

    SELECT p.supplier_id, s.lead_time_days, s.is_active
    INTO   v_supplier_id, v_lead_time_days, v_sup_active
    FROM   products p
           LEFT JOIN suppliers s ON s.supplier_id = p.supplier_id
    WHERE  p.product_id = p_product_id;

    IF v_supplier_id IS NULL THEN
        RAISE e_no_supplier;
    END IF;

    IF v_sup_active = 0 THEN
        RAISE e_inactive_supplier;
    END IF;

    RETURN v_lead_time_days;

EXCEPTION
    WHEN e_invalid_product THEN
        RAISE_APPLICATION_ERROR(-20031, 'Lead-time lookup error: product_id must be a positive number.');
    WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20032, 'Lead-time lookup error: product_id ' || p_product_id || ' was not found.');
    WHEN e_no_supplier THEN
        RAISE_APPLICATION_ERROR(-20033, 'Lead-time lookup error: product_id ' || p_product_id || ' has no assigned supplier.');
    WHEN e_inactive_supplier THEN
        RAISE_APPLICATION_ERROR(-20034, 'Lead-time lookup error: supplier assigned to product_id ' || p_product_id || ' is inactive.');
    WHEN OTHERS THEN
        RAISE_APPLICATION_ERROR(-20099, 'Unexpected error in fn_get_supplier_lead_time: ' || SQLERRM);
END fn_get_supplier_lead_time;
/

SHOW ERRORS FUNCTION fn_get_supplier_lead_time;
