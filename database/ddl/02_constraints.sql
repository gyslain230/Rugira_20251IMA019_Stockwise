-- ============================================================================
-- Student Name : Rugira Gyslain
-- Student ID   : 20251IMA019
-- Group        : Group B
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Instructor   : Eric Maniraguha
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder System
-- Phase        : Phase IV - Tables, Data Loading and Validation
-- Script       : 02_constraints.sql
-- Purpose      : Add all named PK, UQ, CK, and FK constraints (with referential delete rules) and verify ENABLED/VALIDATED status
-- Tablespaces  : Data = STOCKWISE_DATA | Index = STOCKWISE_IDX
--                (Update tablespace names if your Phase III names differ)
-- ============================================================================

SET SERVEROUTPUT ON;
SHOW CON_NAME;

-- ============================================================================
-- SECTION 1: PRIMARY KEY CONSTRAINTS (Backing indexes stored in STOCKWISE_IDX)
-- ============================================================================
ALTER TABLE suppliers
    ADD CONSTRAINT pk_suppliers PRIMARY KEY (supplier_id)
    USING INDEX TABLESPACE stockwise_idx;

ALTER TABLE customers
    ADD CONSTRAINT pk_customers PRIMARY KEY (customer_id)
    USING INDEX TABLESPACE stockwise_idx;

ALTER TABLE products
    ADD CONSTRAINT pk_products PRIMARY KEY (product_id)
    USING INDEX TABLESPACE stockwise_idx;

ALTER TABLE orders
    ADD CONSTRAINT pk_orders PRIMARY KEY (order_id)
    USING INDEX TABLESPACE stockwise_idx;

ALTER TABLE order_items
    ADD CONSTRAINT pk_order_items PRIMARY KEY (order_item_id)
    USING INDEX TABLESPACE stockwise_idx;

ALTER TABLE reorder_requests
    ADD CONSTRAINT pk_reorder_requests PRIMARY KEY (reorder_id)
    USING INDEX TABLESPACE stockwise_idx;

ALTER TABLE inventory_audit_log
    ADD CONSTRAINT pk_inventory_audit_log PRIMARY KEY (audit_id)
    USING INDEX TABLESPACE stockwise_idx;

-- ============================================================================
-- SECTION 2: UNIQUE CONSTRAINTS (Single-column & Composite)
-- ============================================================================
ALTER TABLE suppliers
    ADD CONSTRAINT uq_suppliers_name UNIQUE (supplier_name)
    USING INDEX TABLESPACE stockwise_idx;

ALTER TABLE suppliers
    ADD CONSTRAINT uq_suppliers_email UNIQUE (contact_email)
    USING INDEX TABLESPACE stockwise_idx;

ALTER TABLE products
    ADD CONSTRAINT uq_products_stock_code UNIQUE (stock_code)
    USING INDEX TABLESPACE stockwise_idx;

ALTER TABLE orders
    ADD CONSTRAINT uq_orders_invoice_number UNIQUE (invoice_number)
    USING INDEX TABLESPACE stockwise_idx;

-- Composite UNIQUE constraint: prevents duplicate SKU lines on the same order
ALTER TABLE order_items
    ADD CONSTRAINT uq_order_items_order_prod UNIQUE (order_id, product_id)
    USING INDEX TABLESPACE stockwise_idx;

-- ============================================================================
-- SECTION 3: CHECK CONSTRAINTS (Domain, Range, Date, and Cross-Column Rules)
-- ============================================================================

-- SUPPLIERS checks
ALTER TABLE suppliers
    ADD CONSTRAINT ck_suppliers_email
    CHECK (REGEXP_LIKE(contact_email, '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$'));

ALTER TABLE suppliers
    ADD CONSTRAINT ck_suppliers_lead_time
    CHECK (lead_time_days BETWEEN 1 AND 90);

ALTER TABLE suppliers
    ADD CONSTRAINT ck_suppliers_is_active
    CHECK (is_active IN (0, 1));

-- CUSTOMERS checks
ALTER TABLE customers
    ADD CONSTRAINT ck_customers_id
    CHECK (customer_id > 0);

-- PRODUCTS checks
ALTER TABLE products
    ADD CONSTRAINT ck_products_unit_price
    CHECK (unit_price > 0);

ALTER TABLE products
    ADD CONSTRAINT ck_products_stock_level
    CHECK (current_stock_level >= 0);

ALTER TABLE products
    ADD CONSTRAINT ck_products_reorder_level
    CHECK (reorder_level >= 0);

ALTER TABLE products
    ADD CONSTRAINT ck_products_safety_stock
    CHECK (safety_stock >= 0);

ALTER TABLE products
    ADD CONSTRAINT ck_products_is_active
    CHECK (is_active IN (0, 1));

ALTER TABLE products
    ADD CONSTRAINT ck_products_reorder_safety
    CHECK (reorder_level >= safety_stock);

-- ORDERS checks
ALTER TABLE orders
    ADD CONSTRAINT ck_orders_status
    CHECK (order_status IN ('PENDING', 'COMPLETED', 'CANCELLED'));

-- Cross-column check: COMPLETED/PENDING orders are non-negative; CANCELLED reversals are <= 0
ALTER TABLE orders
    ADD CONSTRAINT ck_orders_amount_status
    CHECK (
        (order_status = 'CANCELLED' AND total_amount <= 0)
        OR (order_status IN ('PENDING', 'COMPLETED') AND total_amount >= 0)
    );

-- ORDER_ITEMS checks
ALTER TABLE order_items
    ADD CONSTRAINT ck_order_items_quantity
    CHECK (quantity <> 0);

ALTER TABLE order_items
    ADD CONSTRAINT ck_order_items_unit_price
    CHECK (unit_price > 0);

ALTER TABLE order_items
    ADD CONSTRAINT ck_order_items_subtotal
    CHECK (subtotal = ROUND(quantity * unit_price, 2));

-- REORDER_REQUESTS checks
ALTER TABLE reorder_requests
    ADD CONSTRAINT ck_reorder_qty_requested
    CHECK (quantity_requested > 0);

ALTER TABLE reorder_requests
    ADD CONSTRAINT ck_reorder_approved_date
    CHECK (approved_date IS NULL OR approved_date >= request_date);

ALTER TABLE reorder_requests
    ADD CONSTRAINT ck_reorder_status
    CHECK (status IN ('PENDING', 'APPROVED', 'FULFILLED', 'CANCELLED'));

ALTER TABLE reorder_requests
    ADD CONSTRAINT ck_reorder_approval_state
    CHECK (
        (status = 'PENDING' AND approved_date IS NULL)
        OR (status IN ('APPROVED', 'FULFILLED') AND approved_date IS NOT NULL)
        OR (status = 'CANCELLED')
    );

-- INVENTORY_AUDIT_LOG checks
ALTER TABLE inventory_audit_log
    ADD CONSTRAINT ck_inv_audit_action_type
    CHECK (action_type IN ('SALE_DEDUCTION', 'RESTOCK_RECEIPT', 'PRICE_UPDATE', 'MANUAL_ADJUSTMENT', 'INITIAL_LOAD'));

ALTER TABLE inventory_audit_log
    ADD CONSTRAINT ck_inv_audit_old_stock
    CHECK (old_stock_level IS NULL OR old_stock_level >= 0);

ALTER TABLE inventory_audit_log
    ADD CONSTRAINT ck_inv_audit_new_stock
    CHECK (new_stock_level IS NULL OR new_stock_level >= 0);

ALTER TABLE inventory_audit_log
    ADD CONSTRAINT ck_inv_audit_old_price
    CHECK (old_unit_price IS NULL OR old_unit_price >= 0);

ALTER TABLE inventory_audit_log
    ADD CONSTRAINT ck_inv_audit_new_price
    CHECK (new_unit_price IS NULL OR new_unit_price >= 0);

-- ============================================================================
-- SECTION 4: FOREIGN KEY CONSTRAINTS WITH EXPLICIT REFERENTIAL DELETE RULES
-- Includes ON DELETE CASCADE, ON DELETE SET NULL, and NO ACTION (Oracle default)
-- ============================================================================

-- 1. PRODUCTS -> SUPPLIERS : ON DELETE SET NULL
-- Products stay in the retail catalog if a vendor closes or is removed
ALTER TABLE products
    ADD CONSTRAINT fk_products_suppliers
    FOREIGN KEY (supplier_id)
    REFERENCES suppliers (supplier_id)
    ON DELETE SET NULL;

-- 2. ORDERS -> CUSTOMERS : NO ACTION (Oracle default)
-- Blocks deleting registered customers who have financial invoice history
ALTER TABLE orders
    ADD CONSTRAINT fk_orders_customers
    FOREIGN KEY (customer_id)
    REFERENCES customers (customer_id);

-- 3. ORDER_ITEMS -> ORDERS : ON DELETE CASCADE
-- Line items have no independent meaning without their parent order header
ALTER TABLE order_items
    ADD CONSTRAINT fk_order_items_orders
    FOREIGN KEY (order_id)
    REFERENCES orders (order_id)
    ON DELETE CASCADE;

-- 4. ORDER_ITEMS -> PRODUCTS : NO ACTION (Oracle default)
-- Protects historical sales revenue; obsolete products must be soft-deleted (is_active = 0)
ALTER TABLE order_items
    ADD CONSTRAINT fk_order_items_products
    FOREIGN KEY (product_id)
    REFERENCES products (product_id);

-- 5. REORDER_REQUESTS -> PRODUCTS : NO ACTION (Oracle default)
-- Preserves auditable purchasing history for every product
ALTER TABLE reorder_requests
    ADD CONSTRAINT fk_reorder_products
    FOREIGN KEY (product_id)
    REFERENCES products (product_id);

-- 6. REORDER_REQUESTS -> SUPPLIERS : NO ACTION (Oracle default)
-- Prevents deleting a supplier while open or historical purchase requisitions exist
ALTER TABLE reorder_requests
    ADD CONSTRAINT fk_reorder_suppliers
    FOREIGN KEY (supplier_id)
    REFERENCES suppliers (supplier_id);

-- 7. INVENTORY_AUDIT_LOG -> PRODUCTS : NO ACTION (Oracle default)
-- Guarantees immutability and traceability of the compliance audit trail
ALTER TABLE inventory_audit_log
    ADD CONSTRAINT fk_inv_audit_products
    FOREIGN KEY (product_id)
    REFERENCES products (product_id);

-- ============================================================================
-- SECTION 5: VERIFY ALL CONSTRAINTS ARE NAMED, ENABLED, AND VALIDATED
-- ============================================================================
SELECT table_name,
       constraint_name,
       constraint_type,
       delete_rule,
       status,
       validated
FROM   user_constraints
WHERE  table_name IN (
           'SUPPLIERS', 'CUSTOMERS', 'PRODUCTS', 'ORDERS',
           'ORDER_ITEMS', 'REORDER_REQUESTS', 'INVENTORY_AUDIT_LOG'
       )
ORDER BY table_name, constraint_type, constraint_name;

-- Confirm ZERO system-generated constraint names (SYS_C%)
SELECT COUNT(*) AS system_generated_constraints
FROM   user_constraints
WHERE  table_name IN (
           'SUPPLIERS', 'CUSTOMERS', 'PRODUCTS', 'ORDERS',
           'ORDER_ITEMS', 'REORDER_REQUESTS', 'INVENTORY_AUDIT_LOG'
       )
  AND  constraint_name LIKE 'SYS_C%';
