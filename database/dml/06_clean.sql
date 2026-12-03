-- ============================================================================
-- Student Name : Rugira Gyslain
-- Student ID   : 20251IMA019
-- Group        : Group [A/B/C/D - UPDATE WITH YOUR GROUP]
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Instructor   : Eric Maniraguha
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder System
-- Phase        : Phase IV - Tables, Data Loading and Validation
-- Script       : 06_clean.sql
-- Purpose      : Clean, standardize, deduplicate, and type-convert STG_ONLINE_RETAIL into STG_ONLINE_RETAIL_CLEAN with full row-count logging
-- Tablespaces  : Data = STOCKWISE_DATA | Index = STOCKWISE_IDX
--                (Update tablespace names if your Phase III names differ)
-- ============================================================================

SET SERVEROUTPUT ON;
SET DEFINE OFF; -- Oracle SQL Developer treats & as a substitution-variable prefix by default (SET DEFINE ON), so it misreads & uppercase inside the Step 1 log message on line 83 of 06_clean.sql ('Trim whitespace & uppercase StockCode/InvoiceNo') as an interactive prompt.

SHOW CON_NAME;

-- ============================================================================
-- SECTION 1: CREATE TYPED CLEAN STAGING TABLE
-- ============================================================================
BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE stg_online_retail_clean PURGE';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

CREATE TABLE stg_online_retail_clean (
    invoice_no    VARCHAR2(20)   CONSTRAINT nn_stg_cln_inv_no NOT NULL,
    stock_code    VARCHAR2(30)   CONSTRAINT nn_stg_cln_stk_cd NOT NULL,
    description   VARCHAR2(200)  CONSTRAINT nn_stg_cln_desc NOT NULL,
    quantity      NUMBER(10)     CONSTRAINT nn_stg_cln_qty NOT NULL,
    invoice_date  TIMESTAMP      CONSTRAINT nn_stg_cln_dt NOT NULL,
    unit_price    NUMBER(10,2)   CONSTRAINT nn_stg_cln_price NOT NULL,
    customer_id   NUMBER(10)     NULL,
    country       VARCHAR2(60)   CONSTRAINT nn_stg_cln_country NOT NULL,
    order_status  VARCHAR2(15)   CONSTRAINT nn_stg_cln_status NOT NULL
) TABLESPACE stockwise_data;

-- Working copy table so raw STG_ONLINE_RETAIL remains untouched for audit reconciliation
BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE stg_work PURGE';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

CREATE TABLE stg_work TABLESPACE stockwise_data AS
SELECT * FROM stg_online_retail;

TRUNCATE TABLE stg_cleaning_log;

-- ============================================================================
-- SECTION 2: EXECUTE AUDITABLE CLEANING PIPELINE & LOG ROWS CHANGED PER STEP
-- ============================================================================
DECLARE
    v_affected  NUMBER;
    v_remaining NUMBER;

    PROCEDURE log_step(p_step NUMBER, p_name VARCHAR2, p_aff NUMBER, p_rem NUMBER) IS
    BEGIN
        INSERT INTO stg_cleaning_log (step_no, step_name, rows_affected, rows_remaining)
        VALUES (p_step, p_name, p_aff, p_rem);
        DBMS_OUTPUT.PUT_LINE('Step ' || LPAD(p_step, 2, '0') || ' | ' ||
                             RPAD(p_name, 55) || ' | Affected: ' || LPAD(p_aff, 7) ||
                             ' | Remaining: ' || LPAD(p_rem, 7));
    END;
BEGIN
    -- Step 0: Baseline raw count
    SELECT COUNT(*) INTO v_remaining FROM stg_work;
    log_step(0, 'Raw rows loaded in STG_ONLINE_RETAIL', v_remaining, v_remaining);

    -- Step 1: Trim whitespace & normalize case on InvoiceNo, StockCode, Description, Country
    UPDATE stg_work
    SET    invoice_no  = UPPER(TRIM(invoice_no)),
           stock_code  = UPPER(TRIM(stock_code)),
           description = TRIM(REGEXP_REPLACE(description, '\s+', ' ')),
           quantity    = TRIM(quantity),
           invoice_date= TRIM(invoice_date),
           unit_price  = TRIM(unit_price),
           customer_id = TRIM(customer_id),
           country     = TRIM(country);
    v_affected := SQL%ROWCOUNT;
    SELECT COUNT(*) INTO v_remaining FROM stg_work;
    log_step(1, 'Trim whitespace & uppercase StockCode/InvoiceNo', v_affected, v_remaining);

    -- Step 2: Standardize non-ISO country spelling variants (EIRE, RSA, Channel Islands)
    UPDATE stg_work
    SET    country = CASE UPPER(country)
                         WHEN 'EIRE'            THEN 'Ireland'
                         WHEN 'RSA'             THEN 'South Africa'
                         WHEN 'CHANNEL ISLANDS' THEN 'United Kingdom'
                         WHEN 'UNSPECIFIED'     THEN 'United Kingdom'
                         ELSE country
                     END
    WHERE  UPPER(country) IN ('EIRE', 'RSA', 'CHANNEL ISLANDS', 'UNSPECIFIED');
    v_affected := SQL%ROWCOUNT;
    SELECT COUNT(*) INTO v_remaining FROM stg_work;
    log_step(2, 'Standardize country variants (EIRE/RSA/Channel Is.)', v_affected, v_remaining);

    -- Step 3: Remove bad-debt adjustment invoices ('A%') and invalid/non-positive prices
    DELETE FROM stg_work
    WHERE  invoice_no LIKE 'A%'
       OR  TO_NUMBER(unit_price DEFAULT NULL ON CONVERSION ERROR) IS NULL
       OR  TO_NUMBER(unit_price DEFAULT NULL ON CONVERSION ERROR) <= 0
       OR  TO_NUMBER(quantity   DEFAULT NULL ON CONVERSION ERROR) IS NULL
       OR  TO_NUMBER(quantity   DEFAULT NULL ON CONVERSION ERROR) = 0;
    v_affected := SQL%ROWCOUNT;
    SELECT COUNT(*) INTO v_remaining FROM stg_work;
    log_step(3, 'Remove bad-debt (A%) & zero/negative/invalid prices', v_affected, v_remaining);

    -- Step 4: Remove missing descriptions & lowercase internal warehouse adjustment notes
    DELETE FROM stg_work
    WHERE  description IS NULL
       OR  LENGTH(description) < 2
       OR  REGEXP_LIKE(description, '^[a-z?\s]+$')
       OR  LOWER(description) IN ('damages', 'damaged', 'check', 'lost', 'missing', 'found', 'adjustment', 'thrown away');
    v_affected := SQL%ROWCOUNT;
    SELECT COUNT(*) INTO v_remaining FROM stg_work;
    log_step(4, 'Remove null descriptions & warehouse note rows', v_affected, v_remaining);

    -- Step 5: Remove non-merchandise service & fee StockCodes
    DELETE FROM stg_work
    WHERE  stock_code IN ('POST', 'DOT', 'M', 'C2', 'D', 'S', 'B', 'PADS',
                          'BANK CHARGES', 'AMAZONFEE', 'CRUK', 'DCGSSBOY', 'DCGSSGIRL')
       OR  stock_code LIKE 'GIFT_0001_%';
    v_affected := SQL%ROWCOUNT;
    SELECT COUNT(*) INTO v_remaining FROM stg_work;
    log_step(5, 'Remove non-merchandise service/fee SKUs', v_affected, v_remaining);

    -- Step 6: Enforce sign alignment (non-cancelled orders must have Qty > 0; 'C%' orders Qty < 0)
    DELETE FROM stg_work
    WHERE  (invoice_no NOT LIKE 'C%' AND TO_NUMBER(quantity) <= 0)
       OR  (invoice_no LIKE 'C%'     AND TO_NUMBER(quantity) >= 0);
    v_affected := SQL%ROWCOUNT;
    SELECT COUNT(*) INTO v_remaining FROM stg_work;
    log_step(6, 'Remove sign-mismatched quantity/invoice records', v_affected, v_remaining);

    -- Step 7: Remove exact duplicate rows across all 8 columns
    DELETE FROM stg_work
    WHERE  ROWID IN (
        SELECT rid FROM (
            SELECT ROWID AS rid,
                   ROW_NUMBER() OVER (
                       PARTITION BY invoice_no, stock_code, description, quantity,
                                    invoice_date, unit_price, customer_id, country
                       ORDER BY ROWID
                   ) AS rn
            FROM   stg_work
        )
        WHERE rn > 1
    );
    v_affected := SQL%ROWCOUNT;
    SELECT COUNT(*) INTO v_remaining FROM stg_work;
    log_step(7, 'Delete exact duplicate rows across all 8 columns', v_affected, v_remaining);

    -- Step 8: Populate typed STG_ONLINE_RETAIL_CLEAN with:
    --   - Multi-format resilient TIMESTAMP conversion
    --   - Sub-penny price rounding to 2 decimals
    --   - Float CustomerID cleanup ('17850.0' -> 17850)
    --   - Canonical (most frequent) Description per StockCode
    --   - Modal (most frequent) Country per CustomerID
    --   - Aggregation of same-SKU multiple scans per Invoice to uphold UQ(order_id, product_id)
    INSERT INTO stg_online_retail_clean (
        invoice_no, stock_code, description, quantity,
        invoice_date, unit_price, customer_id, country, order_status
    )
    WITH parsed AS (
        SELECT SUBSTR(w.invoice_no, 1, 20)                                       AS invoice_no,
               SUBSTR(w.stock_code, 1, 30)                                       AS stock_code,
               SUBSTR(w.description, 1, 200)                                     AS description,
               TRUNC(TO_NUMBER(w.quantity))                                      AS quantity,
               COALESCE(
                   TO_TIMESTAMP(w.invoice_date DEFAULT NULL ON CONVERSION ERROR, 'MM/DD/YYYY HH24:MI'),
                   TO_TIMESTAMP(w.invoice_date DEFAULT NULL ON CONVERSION ERROR, 'MM/DD/YYYY HH24:MI:SS'),
                   TO_TIMESTAMP(w.invoice_date DEFAULT NULL ON CONVERSION ERROR, 'YYYY-MM-DD HH24:MI:SS'),
                   TO_TIMESTAMP(w.invoice_date DEFAULT NULL ON CONVERSION ERROR, 'YYYY-MM-DD HH24:MI'),
                   TO_TIMESTAMP(w.invoice_date DEFAULT NULL ON CONVERSION ERROR, 'DD/MM/YYYY HH24:MI'),
                   TO_TIMESTAMP(w.invoice_date DEFAULT NULL ON CONVERSION ERROR, 'DD-MON-RR HH24:MI:SS'),
                   TO_TIMESTAMP(w.invoice_date DEFAULT NULL ON CONVERSION ERROR, 'DD-MON-YYYY HH24:MI:SS')
               )                                                                 AS invoice_date,
               ROUND(TO_NUMBER(w.unit_price), 2)                                 AS unit_price,
               CASE
                   WHEN w.customer_id IS NOT NULL
                    AND TO_NUMBER(w.customer_id DEFAULT NULL ON CONVERSION ERROR) > 0
                   THEN TRUNC(TO_NUMBER(w.customer_id))
                   ELSE NULL
               END                                                               AS customer_id,
               SUBSTR(NVL(w.country, 'United Kingdom'), 1, 60)                   AS country
        FROM   stg_work w
    ),
    valid_parsed AS (
        SELECT * FROM parsed
        WHERE  invoice_date IS NOT NULL
          AND  unit_price > 0
    ),
    canonical_desc AS (
        SELECT stock_code, description
        FROM (
            SELECT stock_code, description,
                   ROW_NUMBER() OVER (PARTITION BY stock_code ORDER BY COUNT(*) DESC, MAX(invoice_date) DESC) AS rn
            FROM   valid_parsed
            GROUP BY stock_code, description
        )
        WHERE rn = 1
    ),
    modal_country AS (
        SELECT customer_id, country
        FROM (
            SELECT customer_id, country,
                   ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY COUNT(*) DESC, MAX(invoice_date) DESC) AS rn
            FROM   valid_parsed
            WHERE  customer_id IS NOT NULL
            GROUP BY customer_id, country
        )
        WHERE rn = 1
    )
    SELECT vp.invoice_no,
           vp.stock_code,
           cd.description,
           SUM(vp.quantity)                                                        AS quantity,
           MIN(vp.invoice_date)                                                    AS invoice_date,
           ROUND(ABS(SUM(vp.quantity * vp.unit_price)) / ABS(SUM(vp.quantity)), 2) AS unit_price,
           MAX(vp.customer_id)                                                     AS customer_id,
           NVL(MAX(mc.country), MAX(vp.country))                                   AS country,
           CASE WHEN vp.invoice_no LIKE 'C%' THEN 'CANCELLED' ELSE 'COMPLETED' END AS order_status
    FROM   valid_parsed vp
           INNER JOIN canonical_desc cd ON cd.stock_code = vp.stock_code
           LEFT  JOIN modal_country  mc ON mc.customer_id = vp.customer_id
    GROUP BY vp.invoice_no, vp.stock_code, cd.description
    HAVING SUM(vp.quantity) <> 0
       AND ROUND(ABS(SUM(vp.quantity * vp.unit_price)) / ABS(SUM(vp.quantity)), 2) > 0;

    v_remaining := SQL%ROWCOUNT;
    SELECT COUNT(*) - v_remaining INTO v_affected FROM stg_work;
    log_step(8, 'Convert types, canonicalize SKU/Country & merge lines', v_affected, v_remaining);

    COMMIT;
END;
/

-- Drop temporary work copy
DROP TABLE stg_work PURGE;

-- ============================================================================
-- SECTION 3: DISPLAY FULL CLEANING AUDIT SUMMARY
-- ============================================================================
SELECT step_no, step_name, rows_affected, rows_remaining
FROM   stg_cleaning_log
ORDER BY step_no;
