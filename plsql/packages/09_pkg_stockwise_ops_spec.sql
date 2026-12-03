-- ============================================================================
-- Student Name : Rugira Gyslain
-- Student ID   : 20251IMA019
-- Group        : Group B
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Instructor   : Eric Maniraguha
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder System
-- Phase        : Phase V - PL/SQL Development
-- Script       : plsql/packages/09_pkg_stockwise_ops_spec.sql
-- Purpose      : Package specification grouping StockWise inventory, checkout, and replenishment operations
-- ============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;
SET DEFINE OFF;
SHOW CON_NAME;

-- ============================================================================
-- PACKAGE: pkg_stockwise_ops (SPECIFICATION)
-- Purpose: Groups cohesive StockWise retail fulfillment, inventory health,
--          soft-retirement, and bulk replenishment operations behind a clean
--          public API while hiding sensitive audit-writing and duplicate-check
--          helpers inside the package body.
-- ============================================================================
CREATE OR REPLACE PACKAGE pkg_stockwise_ops IS

    -- Shared status & action constants (prevents typo bugs across callers)
    c_status_pending    CONSTANT orders.order_status%TYPE           := 'PENDING';
    c_status_completed  CONSTANT orders.order_status%TYPE           := 'COMPLETED';
    c_status_cancelled  CONSTANT orders.order_status%TYPE           := 'CANCELLED';
    c_action_sale       CONSTANT inventory_audit_log.action_type%TYPE := 'SALE_DEDUCTION';
    c_action_restock    CONSTANT inventory_audit_log.action_type%TYPE := 'RESTOCK_RECEIPT';
    c_action_manual     CONSTANT inventory_audit_log.action_type%TYPE := 'MANUAL_ADJUSTMENT';

    -- Collection types for multi-item atomic POS checkout
    TYPE t_product_id_tab IS TABLE OF products.product_id%TYPE INDEX BY PLS_INTEGER;
    TYPE t_quantity_tab   IS TABLE OF order_items.quantity%TYPE INDEX BY PLS_INTEGER;

    -- Shared package exceptions
    e_empty_cart         EXCEPTION;
    e_array_mismatch     EXCEPTION;
    e_insufficient_stock EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_empty_cart,         -20201);
    PRAGMA EXCEPTION_INIT(e_array_mismatch,     -20202);
    PRAGMA EXCEPTION_INIT(e_insufficient_stock, -20203);

    -- Public Function 1: Classify SKU stock health (CRITICAL / LOW_STOCK / HEALTHY / INACTIVE)
    FUNCTION fn_get_stock_health (
        p_product_id IN products.product_id%TYPE
    ) RETURN VARCHAR2;

    -- Public Function 2: Calculate total completed lifetime spend for a registered customer
    FUNCTION fn_calc_customer_ltv (
        p_customer_id IN customers.customer_id%TYPE
    ) RETURN orders.total_amount%TYPE;

    -- Public Procedure 1: Multi-item atomic POS order checkout (all-or-nothing transaction)
    PROCEDURE prc_process_order_checkout (
        p_customer_id    IN  orders.customer_id%TYPE,
        p_invoice_number IN  orders.invoice_number%TYPE,
        p_product_ids    IN  t_product_id_tab,
        p_quantities     IN  t_quantity_tab,
        p_commit         IN  NUMBER DEFAULT 1,
        p_order_id       OUT orders.order_id%TYPE,
        p_total_amount   OUT orders.total_amount%TYPE,
        p_status_msg     OUT VARCHAR2
    );

    -- Public Procedure 2: Soft-deactivate product, cancel pending reorders, and write audit trail
    PROCEDURE prc_deactivate_product (
        p_product_id       IN  products.product_id%TYPE,
        p_commit           IN  NUMBER DEFAULT 0,
        p_cancelled_orders OUT PLS_INTEGER,
        p_status_msg       OUT VARCHAR2
    );

    -- Public Procedure 3: Execute packaged bulk replenishment sweep using explicit cursor + FORALL
    PROCEDURE prc_run_replenishment_sweep (
        p_batch_limit   IN  PLS_INTEGER DEFAULT NULL,
        p_commit        IN  NUMBER      DEFAULT 0,
        p_created_count OUT PLS_INTEGER,
        p_status_msg    OUT VARCHAR2
    );

END pkg_stockwise_ops;
/

SHOW ERRORS PACKAGE pkg_stockwise_ops;
