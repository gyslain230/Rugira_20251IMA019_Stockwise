-- ============================================================================
-- Student Name : Rugira Gyslain
-- Student ID   : 20251IMA019
-- Group        : Group B
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Instructor   : Eric Maniraguha
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder System
-- Phase        : Phase V - PL/SQL Development
-- Script       : tests/12_verify_compilation.sql
-- Purpose      : Prove all Phase V functions, procedures, and packages compiled with STATUS = VALID and 0 USER_ERRORS
-- ============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;
SET DEFINE OFF;
SHOW CON_NAME;

-- ============================================================================
-- CHECK 1: ALL PHASE V PL/SQL OBJECTS COMPILED WITH STATUS = 'VALID'
-- ============================================================================
SELECT object_name,
       object_type,
       status,
       TO_CHAR(last_ddl_time, 'YYYY-MM-DD HH24:MI:SS') AS last_compiled
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE', 'PACKAGE', 'PACKAGE BODY')
  AND  object_name IN (
           'FN_GET_CONFIG_VALUE',
           'FN_CALC_REORDER_QTY',
           'FN_VALIDATE_STOCK_AVAILABILITY',
           'FN_GET_SUPPLIER_LEAD_TIME',
           'PRC_RECORD_SALE_ITEM',
           'PRC_APPROVE_OR_FULFILL_REORDER',
           'PRC_ADJUST_PRODUCT_PRICE',
           'PRC_BULK_GENERATE_REORDERS',
           'PKG_STOCKWISE_OPS'
       )
ORDER BY object_type, object_name;

-- ============================================================================
-- CHECK 2: CONFIRM ZERO COMPILATION ERRORS IN USER_ERRORS
-- ============================================================================
SELECT COUNT(*) AS total_compilation_errors
FROM   user_errors
WHERE  name IN (
           'FN_GET_CONFIG_VALUE',
           'FN_CALC_REORDER_QTY',
           'FN_VALIDATE_STOCK_AVAILABILITY',
           'FN_GET_SUPPLIER_LEAD_TIME',
           'PRC_RECORD_SALE_ITEM',
           'PRC_APPROVE_OR_FULFILL_REORDER',
           'PRC_ADJUST_PRODUCT_PRICE',
           'PRC_BULK_GENERATE_REORDERS',
           'PKG_STOCKWISE_OPS'
       );

-- ============================================================================
-- CHECK 3: PARAMETER MODES PROOF (IN, OUT, IN OUT COVERAGE)
-- ============================================================================
SELECT NVL(package_name || '.', '') || object_name AS subprogram_name,
       argument_name,
       in_out,
       data_type
FROM   user_arguments
WHERE  (object_name IN (
           'FN_GET_CONFIG_VALUE',
           'FN_CALC_REORDER_QTY',
           'FN_VALIDATE_STOCK_AVAILABILITY',
           'FN_GET_SUPPLIER_LEAD_TIME',
           'PRC_RECORD_SALE_ITEM',
           'PRC_APPROVE_OR_FULFILL_REORDER',
           'PRC_ADJUST_PRODUCT_PRICE',
           'PRC_BULK_GENERATE_REORDERS'
       ) OR package_name = 'PKG_STOCKWISE_OPS')
  AND  argument_name IS NOT NULL
ORDER BY subprogram_name, position;
