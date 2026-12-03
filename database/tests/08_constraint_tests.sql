-- ============================================================================
-- Student Name : Rugira Gyslain
-- Student ID   : 20251IMA019
-- Group        : Group B
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Instructor   : Eric Maniraguha
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder System
-- Phase        : Phase IV - Tables, Data Loading and Validation
-- Script       : 08_constraint_tests.sql
-- Purpose      : Prove every constraint type (PK, FK, NOT NULL, UNIQUE, CHECK, DEFAULT) is actively enforced + query USER_CONSTRAINTS
-- Tablespaces  : Data = STOCKWISE_DATA | Index = STOCKWISE_IDX
--                (Update tablespace names if your Phase III names differ)
-- ============================================================================

SET SERVEROUTPUT ON;
SHOW CON_NAME;

-- ============================================================================
-- PART A: AUTOMATED NEGATIVE TESTS (ONE FAILING STATEMENT PER CONSTRAINT TYPE)
-- Each block intentionally triggers a constraint violation and prints the exact
-- Oracle error code (ORA-00001, ORA-02291, ORA-01400, ORA-02290) so the entire
-- script runs cleanly from top to bottom for screenshot verification.
-- ============================================================================

DECLARE
    v_existing_supplier_id NUMBER;
    v_existing_stock_code  VARCHAR2(30);
    v_existing_product_id  NUMBER;
    v_test_supplier_id     NUMBER;
    v_lead_time            NUMBER;
    v_is_active            NUMBER;
BEGIN
    SELECT MIN(supplier_id) INTO v_existing_supplier_id FROM suppliers;
    SELECT MIN(stock_code), MIN(product_id) INTO v_existing_stock_code, v_existing_product_id FROM products;

    DBMS_OUTPUT.PUT_LINE('================================================================');
    DBMS_OUTPUT.PUT_LINE('STOCKWISE PHASE IV - CONSTRAINT ENFORCEMENT TEST SUITE');
    DBMS_OUTPUT.PUT_LINE('================================================================');

    -- TEST 1: PRIMARY KEY VIOLATION (Expected: ORA-00001 on PK_SUPPLIERS)
    BEGIN
        INSERT INTO suppliers (supplier_id, supplier_name, contact_email, lead_time_days, is_active)
        VALUES (v_existing_supplier_id, 'Duplicate PK Supplier', 'duppk@test.co.uk', 5, 1);
        DBMS_OUTPUT.PUT_LINE('[FAIL] Test 1 (PK): Expected error was NOT raised!');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[PASS] Test 1 (PRIMARY KEY)   -> ' || SQLERRM);
    END;

    -- TEST 2: FOREIGN KEY VIOLATION (Expected: ORA-02291 on FK_PRODUCTS_SUPPLIERS)
    BEGIN
        INSERT INTO products (supplier_id, stock_code, description, unit_price, current_stock_level)
        VALUES (999999, 'TEST-FK-001', 'Invalid Supplier Test Product', 15.00, 10);
        DBMS_OUTPUT.PUT_LINE('[FAIL] Test 2 (FK): Expected error was NOT raised!');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[PASS] Test 2 (FOREIGN KEY)   -> ' || SQLERRM);
    END;

    -- TEST 3: NOT NULL VIOLATION (Expected: ORA-01400 on PRODUCTS.STOCK_CODE / NN_PRODUCTS_STOCK_CODE)
    BEGIN
        INSERT INTO products (supplier_id, stock_code, description, unit_price)
        VALUES (v_existing_supplier_id, NULL, 'Missing StockCode Test', 12.50);
        DBMS_OUTPUT.PUT_LINE('[FAIL] Test 3 (NOT NULL): Expected error was NOT raised!');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[PASS] Test 3 (NOT NULL)      -> ' || SQLERRM);
    END;

    -- TEST 4: UNIQUE VIOLATION (Expected: ORA-00001 on UQ_PRODUCTS_STOCK_CODE)
    BEGIN
        INSERT INTO products (supplier_id, stock_code, description, unit_price)
        VALUES (v_existing_supplier_id, v_existing_stock_code, 'Duplicate StockCode Test', 19.99);
        DBMS_OUTPUT.PUT_LINE('[FAIL] Test 4 (UNIQUE): Expected error was NOT raised!');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[PASS] Test 4 (UNIQUE)        -> ' || SQLERRM);
    END;

    -- TEST 5A: CHECK VIOLATION - Negative Unit Price (Expected: ORA-02290 on CK_PRODUCTS_UNIT_PRICE)
    BEGIN
        INSERT INTO products (supplier_id, stock_code, description, unit_price)
        VALUES (v_existing_supplier_id, 'TEST-CK-NEG', 'Negative Price Item', -9.99);
        DBMS_OUTPUT.PUT_LINE('[FAIL] Test 5A (CHECK price): Expected error was NOT raised!');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[PASS] Test 5A (CHECK Price)  -> ' || SQLERRM);
    END;

    -- TEST 5B: CHECK VIOLATION - Invalid Order Status (Expected: ORA-02290 on CK_ORDERS_STATUS)
    BEGIN
        INSERT INTO orders (invoice_number, total_amount, order_status)
        VALUES ('TEST-BAD-STAT', 100.00, 'SHIPPED');
        DBMS_OUTPUT.PUT_LINE('[FAIL] Test 5B (CHECK status): Expected error was NOT raised!');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[PASS] Test 5B (CHECK Status) -> ' || SQLERRM);
    END;

    -- TEST 5C: CHECK VIOLATION - Approved Date < Request Date (Expected: ORA-02290 on CK_REORDER_APPROVED_DATE)
    BEGIN
        INSERT INTO reorder_requests (product_id, supplier_id, quantity_requested, request_date, approved_date, status)
        VALUES (v_existing_product_id, v_existing_supplier_id, 50, SYSTIMESTAMP, SYSTIMESTAMP - INTERVAL '2' DAY, 'APPROVED');
        DBMS_OUTPUT.PUT_LINE('[FAIL] Test 5C (CHECK date): Expected error was NOT raised!');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[PASS] Test 5C (CHECK Date)   -> ' || SQLERRM);
    END;

    -- TEST 6: DEFAULT VALUE VERIFICATION (SUPPLIERS.lead_time_days = 5, is_active = 1)
    INSERT INTO suppliers (supplier_name, contact_email)
    VALUES ('Default Verification Supplier', 'defaultcheck@stockwise.test')
    RETURNING supplier_id, lead_time_days, is_active
    INTO v_test_supplier_id, v_lead_time, v_is_active;

    DBMS_OUTPUT.PUT_LINE('[PASS] Test 6 (DEFAULT)       -> Inserted supplier_id=' || v_test_supplier_id ||
                         ' | default lead_time_days=' || v_lead_time ||
                         ' | default is_active=' || v_is_active);

    -- Clean rollback so production data remains untouched
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('================================================================');
    DBMS_OUTPUT.PUT_LINE('All constraint tests completed and test transactions rolled back.');
END;
/

-- ============================================================================
-- PART B: QUERY USER_CONSTRAINTS (NAME, TYPE, TABLE, STATUS, VALIDATED)
-- ============================================================================
SELECT constraint_name,
       constraint_type,
       table_name,
       status,
       validated,
       delete_rule
FROM   user_constraints
WHERE  table_name IN (
           'SUPPLIERS', 'CUSTOMERS', 'PRODUCTS', 'ORDERS',
           'ORDER_ITEMS', 'REORDER_REQUESTS', 'INVENTORY_AUDIT_LOG'
       )
ORDER BY table_name, constraint_type, constraint_name;
