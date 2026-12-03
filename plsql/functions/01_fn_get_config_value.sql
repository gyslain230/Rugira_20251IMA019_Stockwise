-- ============================================================================
-- Student Name : Rugira Gyslain
-- Student ID   : 20251IMA019
-- Group        : Group B
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Instructor   : Eric Maniraguha
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder System
-- Phase        : Phase V - PL/SQL Development
-- Script       : plsql/functions/01_fn_get_config_value.sql
-- Purpose      : Lookup function retrieving dynamic business parameters from STOCKWISE_CONFIG
-- ============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;
SET DEFINE OFF;
SHOW CON_NAME;

-- ============================================================================
-- FUNCTION: fn_get_config_value
-- Category: Lookup Function (callable from both SQL queries and PL/SQL)
-- Purpose : Reads a named numeric threshold from STOCKWISE_CONFIG so business
--           rules (multipliers, price-change caps, batch sizes) are never
--           hardcoded inside procedures or packages.
-- ============================================================================
CREATE OR REPLACE FUNCTION fn_get_config_value (
    p_config_key  IN stockwise_config.config_key%TYPE,
    p_default_val IN stockwise_config.config_value%TYPE DEFAULT NULL
) RETURN stockwise_config.config_value%TYPE
IS
    v_value stockwise_config.config_value%TYPE;
    e_invalid_key EXCEPTION;
BEGIN
    IF p_config_key IS NULL OR TRIM(p_config_key) IS NULL THEN
        RAISE e_invalid_key;
    END IF;

    SELECT config_value
    INTO   v_value
    FROM   stockwise_config
    WHERE  config_key = UPPER(TRIM(p_config_key));

    RETURN v_value;

EXCEPTION
    WHEN e_invalid_key THEN
        RAISE_APPLICATION_ERROR(-20001, 'Configuration lookup error: config_key cannot be NULL or blank.');
    WHEN NO_DATA_FOUND THEN
        IF p_default_val IS NOT NULL THEN
            RETURN p_default_val;
        ELSE
            RAISE_APPLICATION_ERROR(
                -20002,
                'Configuration lookup error: parameter "' || UPPER(TRIM(p_config_key)) || '" not found in STOCKWISE_CONFIG.'
            );
        END IF;
    WHEN TOO_MANY_ROWS THEN
        RAISE_APPLICATION_ERROR(-20003, 'Configuration lookup error: duplicate entries detected for key "' || p_config_key || '".');
    WHEN OTHERS THEN
        RAISE_APPLICATION_ERROR(-20099, 'Unexpected error in fn_get_config_value: ' || SQLERRM);
END fn_get_config_value;
/

SHOW ERRORS FUNCTION fn_get_config_value;
