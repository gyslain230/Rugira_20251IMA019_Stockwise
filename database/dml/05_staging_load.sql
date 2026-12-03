-- ============================================================================
-- Student Name : Rugira Gyslain
-- Student ID   : 20251IMA019
-- Group        : Group [A/B/C/D - UPDATE WITH YOUR GROUP]
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Instructor   : Eric Maniraguha
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder System
-- Phase        : Phase IV - Tables, Data Loading and Validation
-- Script       : 05_staging_load.sql
-- Purpose      : Create all-text staging table STG_ONLINE_RETAIL and cleaning audit log STG_CLEANING_LOG for UCI Online Retail load
-- Tablespaces  : Data = STOCKWISE_DATA | Index = STOCKWISE_IDX
--                (Update tablespace names if your Phase III names differ)
-- ============================================================================

SET SERVEROUTPUT ON;
SHOW CON_NAME;

-- ============================================================================
-- SECTION 1: DROP EXISTING STAGING TABLES (OPTIONAL RE-RUN SAFETY)
-- ============================================================================
BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE stg_online_retail PURGE';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/
BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE stg_cleaning_log PURGE';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

-- ============================================================================
-- SECTION 2: CREATE RAW STAGING TABLE (ALL VARCHAR2 TEXT COLUMNS)
-- Every column is VARCHAR2 so ZERO rows are rejected on import regardless of
-- malformed dates, float-formatted CustomerIDs ('17850.0'), sub-penny prices,
-- or embedded warehouse notes.
-- ============================================================================
CREATE TABLE stg_online_retail (
    invoice_no    VARCHAR2(50),
    stock_code    VARCHAR2(50),
    description   VARCHAR2(500),
    quantity      VARCHAR2(50),
    invoice_date  VARCHAR2(50),
    unit_price    VARCHAR2(50),
    customer_id   VARCHAR2(50),
    country       VARCHAR2(100)
) TABLESPACE stockwise_data;

-- ============================================================================
-- SECTION 3: CREATE CLEANING AUDIT LOG TABLE
-- Records exact row counts before, affected, and remaining for every step in
-- 06_clean.sql to guarantee full traceability from raw file to 3NF tables.
-- ============================================================================
CREATE TABLE stg_cleaning_log (
    step_no        NUMBER(3)      CONSTRAINT nn_stg_log_step NOT NULL,
    step_name      VARCHAR2(120)  CONSTRAINT nn_stg_log_name NOT NULL,
    rows_affected  NUMBER(10)     CONSTRAINT nn_stg_log_affected NOT NULL,
    rows_remaining NUMBER(10)     CONSTRAINT nn_stg_log_remaining NOT NULL,
    logged_at      TIMESTAMP      DEFAULT SYSTIMESTAMP
                                  CONSTRAINT nn_stg_log_at NOT NULL,
    CONSTRAINT pk_stg_cleaning_log PRIMARY KEY (step_no)
        USING INDEX TABLESPACE stockwise_idx
) TABLESPACE stockwise_data;

-- ============================================================================
-- SECTION 4: HOW TO LOAD RAW UCI ONLINE RETAIL DATA (541,909 ROWS)
-- ============================================================================
-- OPTION A — Oracle SQL Developer Import Data Wizard (Recommended for .xlsx/.csv):
--   1. Right-click STG_ONLINE_RETAIL in SQL Developer -> "Import Data...".
--   2. Select data/raw/Online Retail.xlsx (or CSV export).
--   3. Keep "Header" checked; map columns 1-to-1:
--        InvoiceNo   -> INVOICE_NO
--        StockCode   -> STOCK_CODE
--        Description -> DESCRIPTION
--        Quantity    -> QUANTITY
--        InvoiceDate -> INVOICE_DATE
--        UnitPrice   -> UNIT_PRICE
--        CustomerID  -> CUSTOMER_ID
--        Country     -> COUNTRY
--   4. Choose Insert Method: "Insert" (batch size 5000) and click Finish.
--
-- OPTION B — SQL*Loader (Fastest for 541,909 CSV rows — ~10 seconds):
--   1. Save "Online Retail.xlsx" as UTF-8 CSV: data/raw/online_retail.csv
--   2. Run from OS terminal:
--        sqlldr userid=<your_user>/<your_pass>@//localhost:1521/<your_pdb> --               control=database/dml/online_retail.ctl --               log=online_retail_load.log bad=online_retail_bad.bad direct=true
-- ============================================================================

-- ============================================================================
-- SECTION 5: VERIFY RAW STAGING LOAD COUNT (Expected: 541,909 rows)
-- Run this query immediately after completing Option A or Option B above.
-- ============================================================================
SELECT COUNT(*) AS raw_staging_row_count FROM stg_online_retail;

SELECT * FROM stg_online_retail FETCH FIRST 10 ROWS ONLY;
