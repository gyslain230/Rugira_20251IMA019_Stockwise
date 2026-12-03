-- ============================================================================
-- Student Name : Rugira Gyslain
-- Student ID   : 20251IMA019
-- Group        : Group [A/B/C/D - UPDATE WITH YOUR GROUP]
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Instructor   : Eric Maniraguha
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder System
-- Phase        : Phase V - PL/SQL Development
-- Script       : plsql/00_setup_config.sql
-- Purpose      : Create STOCKWISE_CONFIG lookup table for tunable business parameters (no hardcoded thresholds in PL/SQL)
-- ============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;
SET DEFINE OFF;
SHOW CON_NAME;

-- ============================================================================
-- SECTION 1: CREATE CONFIGURATION TABLE (IDEMPOTENT RE-RUN SAFETY)
-- Stores adjustable business rules in STOCKWISE_DATA (PK in STOCKWISE_IDX)
-- so administrators can change thresholds without recompiling PL/SQL objects.
-- ============================================================================
BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE stockwise_config PURGE';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE != -942 THEN
            RAISE;
        END IF;
END;
/

CREATE TABLE stockwise_config (
    config_key    VARCHAR2(50)   CONSTRAINT nn_sw_cfg_key NOT NULL,
    config_value  NUMBER(12,2)   CONSTRAINT nn_sw_cfg_val NOT NULL,
    description   VARCHAR2(200)  CONSTRAINT nn_sw_cfg_desc NOT NULL,
    updated_at    TIMESTAMP      DEFAULT SYSTIMESTAMP
                                 CONSTRAINT nn_sw_cfg_upd_at NOT NULL,
    CONSTRAINT pk_stockwise_config PRIMARY KEY (config_key)
        USING INDEX TABLESPACE stockwise_idx,
    CONSTRAINT ck_sw_cfg_val_positive CHECK (config_value >= 0)
) TABLESPACE stockwise_data;

-- ============================================================================
-- SECTION 2: SEED TUNABLE BUSINESS PARAMETERS
-- ============================================================================
INSERT INTO stockwise_config (config_key, config_value, description)
VALUES ('REORDER_MULTIPLIER', 3, 'Target stock multiplier of reorder_level when computing optimal replenishment quantity');

INSERT INTO stockwise_config (config_key, config_value, description)
VALUES ('MIN_REORDER_QTY', 50, 'Minimum economic order quantity (units) for any automated supplier requisition');

INSERT INTO stockwise_config (config_key, config_value, description)
VALUES ('MAX_PRICE_CHANGE_PCT', 50, 'Maximum allowed single-step unit price increase or decrease percentage');

INSERT INTO stockwise_config (config_key, config_value, description)
VALUES ('BULK_FETCH_LIMIT', 100, 'Default batch size for BULK COLLECT LIMIT processing during replenishment sweeps');

INSERT INTO stockwise_config (config_key, config_value, description)
VALUES ('LEAD_TIME_WEIGHT_UNITS', 5, 'Extra buffer units added per supplier lead-time day on urgent replenishments');

COMMIT;

-- ============================================================================
-- SECTION 3: VERIFY CONFIGURATION TABLE AND SEEDED PARAMETERS
-- ============================================================================
SELECT config_key, config_value, description
FROM   stockwise_config
ORDER BY config_key;
