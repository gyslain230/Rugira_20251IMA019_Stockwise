-- ============================================================================
-- Student Name : Rugira Gyslain
-- Student ID   : 20251IMA019
-- Group        : Group B
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Instructor   : Eric Maniraguha
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder System
-- Phase        : Phase V - PL/SQL Development
-- Script       : plsql/procedures/08_prc_bulk_generate_reorders.sql
-- Purpose      : Batch replenishment procedure using an EXPLICIT CURSOR, BULK COLLECT LIMIT, and FORALL SAVE EXCEPTIONS
-- ============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;
SET DEFINE OFF;
SHOW CON_NAME;

-- ============================================================================
-- PROCEDURE: prc_bulk_generate_reorders
-- Parameters: IN  (p_batch_limit, p_commit)
--             OUT (p_scanned_count, p_created_count, p_error_count, p_status_msg)
-- Highlights:
--   - Explicit parameterized cursor cur_low_stock_skus
--   - BULK COLLECT ... LIMIT v_limit to bound PGA memory usage
--   - FORALL ... SAVE EXCEPTIONS to minimize PL/SQL-to-SQL context switches
--   - Controlled SAVEPOINT / optional COMMIT for caller flexibility
-- ============================================================================
CREATE OR REPLACE PROCEDURE prc_bulk_generate_reorders (
    p_batch_limit   IN  PLS_INTEGER DEFAULT NULL,
    p_commit        IN  NUMBER      DEFAULT 0,
    p_scanned_count OUT PLS_INTEGER,
    p_created_count OUT PLS_INTEGER,
    p_error_count   OUT PLS_INTEGER,
    p_status_msg    OUT VARCHAR2
)
IS
    -- Explicit cursor over all active low-stock products without an existing PENDING reorder
    CURSOR cur_low_stock_skus IS
        SELECT p.product_id,
               p.supplier_id
        FROM   products p
               INNER JOIN suppliers s ON s.supplier_id = p.supplier_id
        WHERE  p.is_active = 1
          AND  s.is_active = 1
          AND  p.current_stock_level <= p.reorder_level
          AND  NOT EXISTS (
                   SELECT 1
                   FROM   reorder_requests r
                   WHERE  r.product_id = p.product_id
                     AND  r.status = 'PENDING'
               )
        ORDER BY p.current_stock_level ASC, p.product_id ASC;

    TYPE t_prod_id_tab IS TABLE OF products.product_id%TYPE INDEX BY PLS_INTEGER;
    TYPE t_sup_id_tab  IS TABLE OF products.supplier_id%TYPE INDEX BY PLS_INTEGER;
    TYPE t_qty_tab     IS TABLE OF reorder_requests.quantity_requested%TYPE INDEX BY PLS_INTEGER;

    v_prod_ids   t_prod_id_tab;
    v_sup_ids    t_sup_id_tab;
    v_qty_reqs   t_qty_tab;

    v_limit      PLS_INTEGER;
    v_batch_err  PLS_INTEGER;

    e_invalid_limit EXCEPTION;
    e_forall_errors EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_forall_errors, -24381);
BEGIN
    p_scanned_count := 0;
    p_created_count := 0;
    p_error_count   := 0;

    SAVEPOINT sp_bulk_reorders;

    v_limit := NVL(p_batch_limit, TRUNC(fn_get_config_value('BULK_FETCH_LIMIT', 100)));
    IF v_limit <= 0 THEN
        RAISE e_invalid_limit;
    END IF;

    OPEN cur_low_stock_skus;
    LOOP
        FETCH cur_low_stock_skus
        BULK COLLECT INTO v_prod_ids, v_sup_ids
        LIMIT v_limit;

        EXIT WHEN v_prod_ids.COUNT = 0;

        p_scanned_count := p_scanned_count + v_prod_ids.COUNT;
        v_qty_reqs.DELETE;

        -- Compute optimal replenishment quantity per SKU in memory
        FOR i IN 1 .. v_prod_ids.COUNT LOOP
            v_qty_reqs(i) := fn_calc_reorder_qty(v_prod_ids(i));
        END LOOP;

        -- Bulk insert all new PENDING requisitions in a single context switch
        BEGIN
            FORALL i IN 1 .. v_prod_ids.COUNT SAVE EXCEPTIONS
                INSERT INTO reorder_requests (
                    product_id, supplier_id, quantity_requested, request_date, approved_date, status
                ) VALUES (
                    v_prod_ids(i), v_sup_ids(i), v_qty_reqs(i), SYSTIMESTAMP, NULL, 'PENDING'
                );

            p_created_count := p_created_count + SQL%ROWCOUNT;

        EXCEPTION
            WHEN e_forall_errors THEN
                v_batch_err     := SQL%BULK_EXCEPTIONS.COUNT;
                p_error_count   := p_error_count + v_batch_err;
                p_created_count := p_created_count + (v_prod_ids.COUNT - v_batch_err);

                FOR e_idx IN 1 .. v_batch_err LOOP
                    DBMS_OUTPUT.PUT_LINE(
                        'Bulk insert warning on product_id=' ||
                        v_prod_ids(SQL%BULK_EXCEPTIONS(e_idx).ERROR_INDEX) ||
                        ' -> ' || SQLERRM(-SQL%BULK_EXCEPTIONS(e_idx).ERROR_CODE)
                    );
                END LOOP;
        END;
    END LOOP;
    CLOSE cur_low_stock_skus;

    IF p_commit = 1 THEN
        COMMIT;
    END IF;

    p_status_msg := 'Bulk sweep complete: scanned=' || p_scanned_count ||
                    ', created=' || p_created_count ||
                    ', errors=' || p_error_count || '.';

EXCEPTION
    WHEN e_invalid_limit THEN
        RAISE_APPLICATION_ERROR(-20131, 'Bulk reorder error: p_batch_limit must be greater than zero.');
    WHEN OTHERS THEN
        IF cur_low_stock_skus%ISOPEN THEN
            CLOSE cur_low_stock_skus;
        END IF;
        ROLLBACK TO sp_bulk_reorders;
        IF SQLCODE BETWEEN -20999 AND -20000 THEN
            RAISE;
        ELSE
            RAISE_APPLICATION_ERROR(-20199, 'Unexpected error in prc_bulk_generate_reorders: ' || SQLERRM);
        END IF;
END prc_bulk_generate_reorders;
/

SHOW ERRORS PROCEDURE prc_bulk_generate_reorders;
