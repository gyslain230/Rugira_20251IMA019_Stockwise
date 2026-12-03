-- ============================================================================
-- Student Name : Rugira Gyslain
-- Student ID   : 20251IMA019
-- Group        : Group B
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Instructor   : Eric Maniraguha
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder System
-- Phase        : Phase IV - Tables, Data Loading and Validation
-- Script       : 01_create_tables.sql
-- Purpose      : Create sequences and 7 normalized (3NF) tables in Phase III data tablespace (parent tables before child tables)
-- Tablespaces  : Data = STOCKWISE_DATA | Index = STOCKWISE_IDX
--                (Update tablespace names if your Phase III names differ)
-- ============================================================================

SET SERVEROUTPUT ON;
SHOW CON_NAME;

-- ============================================================================
-- OPTIONAL CLEANUP BLOCK (uncomment if re-running from scratch)
-- ============================================================================
/*
DROP TABLE inventory_audit_log CASCADE CONSTRAINTS PURGE;
DROP TABLE reorder_requests    CASCADE CONSTRAINTS PURGE;
DROP TABLE order_items         CASCADE CONSTRAINTS PURGE;
DROP TABLE orders              CASCADE CONSTRAINTS PURGE;
DROP TABLE products            CASCADE CONSTRAINTS PURGE;
DROP TABLE customers           CASCADE CONSTRAINTS PURGE;
DROP TABLE suppliers           CASCADE CONSTRAINTS PURGE;

DROP SEQUENCE seq_inv_audit_id;
DROP SEQUENCE seq_reorder_requests_id;
DROP SEQUENCE seq_order_items_id;
DROP SEQUENCE seq_orders_id;
DROP SEQUENCE seq_products_id;
DROP SEQUENCE seq_suppliers_id;
*/

-- ============================================================================
-- SECTION 1: SEQUENCES FOR SURROGATE PRIMARY KEYS
-- Using explicit sequences + DEFAULT seq.NEXTVAL avoids implicit Oracle
-- SYS_C% NOT NULL constraints created by IDENTITY columns, keeping 100% of
-- constraints explicitly named per Phase IV naming conventions.
-- ============================================================================
CREATE SEQUENCE seq_suppliers_id        START WITH 101   INCREMENT BY 1 NOCACHE NOCYCLE;
CREATE SEQUENCE seq_products_id         START WITH 1001  INCREMENT BY 1 CACHE 50 NOCYCLE;
CREATE SEQUENCE seq_orders_id           START WITH 5001  INCREMENT BY 1 CACHE 100 NOCYCLE;
CREATE SEQUENCE seq_order_items_id      START WITH 90001 INCREMENT BY 1 CACHE 500 NOCYCLE;
CREATE SEQUENCE seq_reorder_requests_id START WITH 7001  INCREMENT BY 1 CACHE 20 NOCYCLE;
CREATE SEQUENCE seq_inv_audit_id        START WITH 80001 INCREMENT BY 1 CACHE 100 NOCYCLE;

-- ============================================================================
-- SECTION 2: PARENT TABLES (CREATED FIRST)
-- ============================================================================

-- 1. SUPPLIERS (Parent of PRODUCTS and REORDER_REQUESTS)
CREATE TABLE suppliers (
    supplier_id     NUMBER(10)     DEFAULT seq_suppliers_id.NEXTVAL
                                   CONSTRAINT nn_suppliers_id NOT NULL,
    supplier_name   VARCHAR2(120)  CONSTRAINT nn_suppliers_name NOT NULL,
    contact_email   VARCHAR2(150)  CONSTRAINT nn_suppliers_email NOT NULL,
    lead_time_days  NUMBER(3)      DEFAULT 5
                                   CONSTRAINT nn_suppliers_lead_time NOT NULL,
    is_active       NUMBER(1)      DEFAULT 1
                                   CONSTRAINT nn_suppliers_is_active NOT NULL
) TABLESPACE stockwise_data;

-- 2. CUSTOMERS (Parent of ORDERS)
-- Uses anonymized natural key from UCI Online Retail (CustomerID)
CREATE TABLE customers (
    customer_id     NUMBER(10)     CONSTRAINT nn_customers_id NOT NULL,
    customer_name   VARCHAR2(100)  CONSTRAINT nn_customers_name NOT NULL,
    country_name    VARCHAR2(60)   DEFAULT 'United Kingdom'
                                   CONSTRAINT nn_customers_country NOT NULL,
    created_date    DATE           DEFAULT SYSDATE
                                   CONSTRAINT nn_customers_created_date NOT NULL
) TABLESPACE stockwise_data;

-- ============================================================================
-- SECTION 3: CHILD & JUNCTION TABLES (DEPENDENCY ORDER)
-- ============================================================================

-- 3. PRODUCTS (Child of SUPPLIERS; Parent of ORDER_ITEMS, REORDER_REQUESTS, INVENTORY_AUDIT_LOG)
-- supplier_id is intentionally NULLABLE so ON DELETE SET NULL preserves product catalog history
CREATE TABLE products (
    product_id          NUMBER(10)     DEFAULT seq_products_id.NEXTVAL
                                       CONSTRAINT nn_products_id NOT NULL,
    supplier_id         NUMBER(10)     NULL,
    stock_code          VARCHAR2(30)   CONSTRAINT nn_products_stock_code NOT NULL,
    description         VARCHAR2(200)  CONSTRAINT nn_products_description NOT NULL,
    unit_price          NUMBER(10,2)   CONSTRAINT nn_products_unit_price NOT NULL,
    current_stock_level NUMBER(10)     DEFAULT 0
                                       CONSTRAINT nn_products_stock_level NOT NULL,
    reorder_level       NUMBER(10)     DEFAULT 20
                                       CONSTRAINT nn_products_reorder_level NOT NULL,
    safety_stock        NUMBER(10)     DEFAULT 10
                                       CONSTRAINT nn_products_safety_stock NOT NULL,
    is_active           NUMBER(1)      DEFAULT 1
                                       CONSTRAINT nn_products_is_active NOT NULL
) TABLESPACE stockwise_data;

-- 4. ORDERS (Child of CUSTOMERS; Parent of ORDER_ITEMS)
-- customer_id is NULLABLE to support unregistered guest POS checkouts
CREATE TABLE orders (
    order_id        NUMBER(10)     DEFAULT seq_orders_id.NEXTVAL
                                   CONSTRAINT nn_orders_id NOT NULL,
    customer_id     NUMBER(10)     NULL,
    invoice_number  VARCHAR2(20)   CONSTRAINT nn_orders_invoice_no NOT NULL,
    order_date      TIMESTAMP      DEFAULT SYSTIMESTAMP
                                   CONSTRAINT nn_orders_order_date NOT NULL,
    total_amount    NUMBER(12,2)   DEFAULT 0
                                   CONSTRAINT nn_orders_total_amount NOT NULL,
    order_status    VARCHAR2(15)   DEFAULT 'COMPLETED'
                                   CONSTRAINT nn_orders_status NOT NULL
) TABLESPACE stockwise_data;

-- 5. ORDER_ITEMS (Junction table resolving M:N between ORDERS and PRODUCTS)
CREATE TABLE order_items (
    order_item_id   NUMBER(12)     DEFAULT seq_order_items_id.NEXTVAL
                                   CONSTRAINT nn_order_items_id NOT NULL,
    order_id        NUMBER(10)     CONSTRAINT nn_order_items_order_id NOT NULL,
    product_id      NUMBER(10)     CONSTRAINT nn_order_items_product_id NOT NULL,
    quantity        NUMBER(10)     CONSTRAINT nn_order_items_quantity NOT NULL,
    unit_price      NUMBER(10,2)   CONSTRAINT nn_order_items_unit_price NOT NULL,
    subtotal        NUMBER(12,2)   CONSTRAINT nn_order_items_subtotal NOT NULL
) TABLESPACE stockwise_data;

-- 6. REORDER_REQUESTS (Child of PRODUCTS and SUPPLIERS)
CREATE TABLE reorder_requests (
    reorder_id          NUMBER(10)     DEFAULT seq_reorder_requests_id.NEXTVAL
                                       CONSTRAINT nn_reorder_id NOT NULL,
    product_id          NUMBER(10)     CONSTRAINT nn_reorder_product_id NOT NULL,
    supplier_id         NUMBER(10)     CONSTRAINT nn_reorder_supplier_id NOT NULL,
    quantity_requested  NUMBER(10)     CONSTRAINT nn_reorder_qty_req NOT NULL,
    request_date        TIMESTAMP      DEFAULT SYSTIMESTAMP
                                       CONSTRAINT nn_reorder_req_date NOT NULL,
    approved_date       TIMESTAMP      NULL,
    status              VARCHAR2(15)   DEFAULT 'PENDING'
                                       CONSTRAINT nn_reorder_status NOT NULL
) TABLESPACE stockwise_data;

-- 7. INVENTORY_AUDIT_LOG (Child of PRODUCTS - append-only compliance log)
CREATE TABLE inventory_audit_log (
    audit_id        NUMBER(12)     DEFAULT seq_inv_audit_id.NEXTVAL
                                   CONSTRAINT nn_inv_audit_id NOT NULL,
    product_id      NUMBER(10)     CONSTRAINT nn_inv_audit_product_id NOT NULL,
    action_type     VARCHAR2(30)   CONSTRAINT nn_inv_audit_action_type NOT NULL,
    old_stock_level NUMBER(10)     NULL,
    new_stock_level NUMBER(10)     NULL,
    old_unit_price  NUMBER(10,2)   NULL,
    new_unit_price  NUMBER(10,2)   NULL,
    changed_by      VARCHAR2(60)   DEFAULT USER
                                   CONSTRAINT nn_inv_audit_changed_by NOT NULL,
    changed_at      TIMESTAMP      DEFAULT SYSTIMESTAMP
                                   CONSTRAINT nn_inv_audit_changed_at NOT NULL
) TABLESPACE stockwise_data;

-- ============================================================================
-- VERIFY TABLE CREATION & TABLESPACE PLACEMENT
-- ============================================================================
SELECT table_name, tablespace_name, status
FROM   user_tables
WHERE  table_name IN (
           'SUPPLIERS', 'CUSTOMERS', 'PRODUCTS', 'ORDERS',
           'ORDER_ITEMS', 'REORDER_REQUESTS', 'INVENTORY_AUDIT_LOG'
       )
ORDER BY table_name;
