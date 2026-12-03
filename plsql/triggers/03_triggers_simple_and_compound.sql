/*
 * Author      : Rugira Gyslain
 * Student ID  : 20251IMA019
 * Group       : B
 * Project     : StockWise Inventory & Retail Management System (TUE_20251IMA019_GYSLAIN_SW_DB)
 * File        : plsql/triggers/03_triggers_simple_and_compound.sql
 * Description : Simple triggers on 5 core tables + 1 compound trigger on PRODUCTS.
 */

-- ============================================================================
-- PART A: SIMPLE STATEMENT-LEVEL TRIGGERS (5 Protected Core Tables)
-- ============================================================================

CREATE OR REPLACE TRIGGER trg_customers_dml_guard
BEFORE INSERT OR UPDATE OR DELETE ON customers
DECLARE
    v_op VARCHAR2(10) := CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END;
BEGIN
    prc_enforce_dml_rule('CUSTOMERS', v_op);
END;
/

CREATE OR REPLACE TRIGGER trg_suppliers_dml_guard
BEFORE INSERT OR UPDATE OR DELETE ON suppliers
DECLARE
    v_op VARCHAR2(10) := CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END;
BEGIN
    prc_enforce_dml_rule('SUPPLIERS', v_op);
END;
/

CREATE OR REPLACE TRIGGER trg_orders_dml_guard
BEFORE INSERT OR UPDATE OR DELETE ON orders
DECLARE
    v_op VARCHAR2(10) := CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END;
BEGIN
    prc_enforce_dml_rule('ORDERS', v_op);
END;
/

CREATE OR REPLACE TRIGGER trg_order_items_dml_guard
BEFORE INSERT OR UPDATE OR DELETE ON order_items
DECLARE
    v_op VARCHAR2(10) := CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END;
BEGIN
    prc_enforce_dml_rule('ORDER_ITEMS', v_op);
END;
/

CREATE OR REPLACE TRIGGER trg_reorder_requests_dml_guard
BEFORE INSERT OR UPDATE OR DELETE ON reorder_requests
DECLARE
    v_op VARCHAR2(10) := CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END;
BEGIN
    prc_enforce_dml_rule('REORDER_REQUESTS', v_op);
END;
/

-- ============================================================================
-- PART B: COMPOUND TRIGGER ON PRODUCTS
--   Justified because:
--   1. Evaluates weekday/holiday rule once in BEFORE STATEMENT (no audit spam on bulk DML).
--   2. Tracks exact affected row count across BEFORE EACH ROW in shared trigger memory.
--   3. Safely queries PRODUCTS in AFTER STATEMENT without hitting ORA-04091 (mutating table).
-- ============================================================================

CREATE OR REPLACE TRIGGER trg_cmp_products_dml_guard
FOR INSERT OR UPDATE OR DELETE ON products
COMPOUND TRIGGER
    v_op           VARCHAR2(10);
    v_eval_date    DATE;
    v_status       VARCHAR2(400);
    v_row_count    PLS_INTEGER := 0;
    v_total_prods  NUMBER := 0;

    BEFORE STATEMENT IS
    BEGIN
        v_op        := CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END;
        v_eval_date := pkg_dml_guard.get_effective_date;
        v_row_count := 0;
        v_status    := fn_check_dml_restriction(v_eval_date);

        IF v_status LIKE 'DENIED%' THEN
            prc_log_dml_attempt(
                p_table_name    => 'PRODUCTS',
                p_operation     => v_op,
                p_result        => 'DENIED',
                p_reason        => v_status,
                p_eval_date     => v_eval_date,
                p_rows_affected => 0
            );
            RAISE_APPLICATION_ERROR(-20001, '[PRODUCTS - ' || v_op || '] ' || v_status);
        END IF;
    END BEFORE STATEMENT;

    BEFORE EACH ROW IS
    BEGIN
        v_row_count := v_row_count + 1;
    END BEFORE EACH ROW;

    AFTER STATEMENT IS
    BEGIN
        -- Querying PRODUCTS here is safe; doing this in a simple FOR EACH ROW trigger raises ORA-04091
        SELECT COUNT(*) INTO v_total_prods FROM products;

        prc_log_dml_attempt(
            p_table_name    => 'PRODUCTS',
            p_operation     => v_op,
            p_result        => 'ALLOWED',
            p_reason        => 'Permitted weekend DML on ' || TO_CHAR(v_eval_date, 'YYYY-MM-DD')
                               || ' | Rows affected: ' || v_row_count
                               || ' | Post-DML catalog size: ' || v_total_prods,
            p_eval_date     => v_eval_date,
            p_rows_affected => v_row_count
        );
    END AFTER STATEMENT;
END trg_cmp_products_dml_guard;
/

-- Confirm all triggers compiled cleanly
SELECT trigger_name, table_name, trigger_type, status
FROM user_triggers
WHERE trigger_name LIKE 'TRG_%'
ORDER BY trigger_name;
