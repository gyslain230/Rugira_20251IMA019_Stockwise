-- ============================================================================
-- Student Name : Rugira Gyslain
-- Student ID   : 20251IMA019
-- Group        : Group [A/B/C/D - UPDATE WITH YOUR GROUP]
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Instructor   : Eric Maniraguha
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder System
-- Phase        : Phase IV - Tables, Data Loading and Validation
-- Script       : 09_cascade_tests.sql
-- Purpose      : Demonstrate ON DELETE CASCADE, ON DELETE SET NULL, and NO ACTION using isolated test rows with clean ROLLBACK
-- Tablespaces  : Data = STOCKWISE_DATA | Index = STOCKWISE_IDX
--                (Update tablespace names if your Phase III names differ)
-- ============================================================================

SET SERVEROUTPUT ON;
SHOW CON_NAME;

-- ============================================================================
-- TEST 1: ON DELETE CASCADE (fk_order_items_orders: ORDER_ITEMS -> ORDERS)
-- Deleting a parent ORDER automatically deletes its child ORDER_ITEMS rows.
-- ============================================================================
DECLARE
    v_order_id   NUMBER;
    v_prod_1     NUMBER;
    v_prod_2     NUMBER;
    v_cnt_before NUMBER;
    v_cnt_after  NUMBER;
BEGIN
    SELECT MIN(product_id), MAX(product_id) INTO v_prod_1, v_prod_2 FROM products;

    -- Insert isolated test parent order
    INSERT INTO orders (customer_id, invoice_number, total_amount, order_status)
    VALUES (NULL, 'TEST-CASC-9999', 50.00, 'PENDING')
    RETURNING order_id INTO v_order_id;

    -- Insert 2 child order_items
    INSERT INTO order_items (order_id, product_id, quantity, unit_price, subtotal)
    VALUES (v_order_id, v_prod_1, 2, 10.00, 20.00);

    INSERT INTO order_items (order_id, product_id, quantity, unit_price, subtotal)
    VALUES (v_order_id, v_prod_2, 3, 10.00, 30.00);

    SELECT COUNT(*) INTO v_cnt_before FROM order_items WHERE order_id = v_order_id;

    -- Delete parent order
    DELETE FROM orders WHERE order_id = v_order_id;

    SELECT COUNT(*) INTO v_cnt_after FROM order_items WHERE order_id = v_order_id;

    DBMS_OUTPUT.PUT_LINE('--- TEST 1: ON DELETE CASCADE (ORDERS -> ORDER_ITEMS) ---');
    DBMS_OUTPUT.PUT_LINE('Child ORDER_ITEMS count BEFORE deleting parent order : ' || v_cnt_before);
    DBMS_OUTPUT.PUT_LINE('Child ORDER_ITEMS count AFTER  deleting parent order : ' || v_cnt_after);
    ROLLBACK;
END;
/

-- ============================================================================
-- TEST 2: ON DELETE SET NULL (fk_products_suppliers: PRODUCTS -> SUPPLIERS)
-- Deleting a parent SUPPLIER retains child PRODUCTS and sets supplier_id = NULL.
-- ============================================================================
DECLARE
    v_sup_id       NUMBER;
    v_prod_id      NUMBER;
    v_sup_before   NUMBER;
    v_sup_after    NUMBER;
    v_prod_exists  NUMBER;
BEGIN
    -- Create isolated test supplier
    INSERT INTO suppliers (supplier_name, contact_email, lead_time_days, is_active)
    VALUES ('Temporary Vendor For SetNull Test', 'tempvendor@setnull.test', 4, 1)
    RETURNING supplier_id INTO v_sup_id;

    -- Create isolated test product referencing that supplier
    INSERT INTO products (supplier_id, stock_code, description, unit_price, current_stock_level)
    VALUES (v_sup_id, 'TEST-SETNULL-01', 'Set Null Demo Product', 24.50, 50)
    RETURNING product_id INTO v_prod_id;

    SELECT supplier_id INTO v_sup_before FROM products WHERE product_id = v_prod_id;

    -- Delete parent supplier
    DELETE FROM suppliers WHERE supplier_id = v_sup_id;

    SELECT COUNT(*), MAX(supplier_id)
    INTO   v_prod_exists, v_sup_after
    FROM   products
    WHERE  product_id = v_prod_id;

    DBMS_OUTPUT.PUT_LINE('--- TEST 2: ON DELETE SET NULL (SUPPLIERS -> PRODUCTS) ---');
    DBMS_OUTPUT.PUT_LINE('PRODUCTS.supplier_id BEFORE deleting supplier : ' || v_sup_before);
    DBMS_OUTPUT.PUT_LINE('Product row still exists AFTER delete? (1=Yes): ' || v_prod_exists);
    DBMS_OUTPUT.PUT_LINE('PRODUCTS.supplier_id AFTER  deleting supplier : ' || NVL(TO_CHAR(v_sup_after), 'NULL'));
    ROLLBACK;
END;
/

-- ============================================================================
-- TEST 3: NO ACTION (fk_orders_customers: ORDERS -> CUSTOMERS)
-- Deleting a parent CUSTOMER who has orders MUST be rejected with ORA-02292.
-- ============================================================================
DECLARE
    v_cust_id NUMBER;
BEGIN
    SELECT customer_id
    INTO   v_cust_id
    FROM   orders
    WHERE  customer_id IS NOT NULL
    FETCH FIRST 1 ROWS ONLY;

    DBMS_OUTPUT.PUT_LINE('--- TEST 3: NO ACTION (CUSTOMERS -> ORDERS) ---');
    DBMS_OUTPUT.PUT_LINE('Attempting to delete registered customer_id = ' || v_cust_id || ' who has orders...');

    DELETE FROM customers WHERE customer_id = v_cust_id;

    DBMS_OUTPUT.PUT_LINE('[FAIL] Expected ORA-02292 was NOT raised!');
    ROLLBACK;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('[PASS] Oracle blocked deletion as expected -> ' || SQLERRM);
        ROLLBACK;
END;
/

-- ============================================================================
-- TEST 4: NO ACTION (fk_order_items_products: ORDER_ITEMS -> PRODUCTS)
-- Deleting a PRODUCT with historical sales MUST be rejected with ORA-02292.
-- ============================================================================
DECLARE
    v_prod_id NUMBER;
BEGIN
    SELECT product_id
    INTO   v_prod_id
    FROM   order_items
    FETCH FIRST 1 ROWS ONLY;

    DBMS_OUTPUT.PUT_LINE('--- TEST 4: NO ACTION (PRODUCTS -> ORDER_ITEMS) ---');
    DBMS_OUTPUT.PUT_LINE('Attempting to delete sold product_id = ' || v_prod_id || '...');

    DELETE FROM products WHERE product_id = v_prod_id;

    DBMS_OUTPUT.PUT_LINE('[FAIL] Expected ORA-02292 was NOT raised!');
    ROLLBACK;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('[PASS] Oracle blocked deletion as expected -> ' || SQLERRM);
        ROLLBACK;
END;
/
