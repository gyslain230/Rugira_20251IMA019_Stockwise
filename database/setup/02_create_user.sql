-- ============================================================================
-- File:         database/setup/02_create_user.sql
-- Student Name: Rugira Gyslain
-- Student ID:   20251IMA019
-- Group:        Group A (tue)
-- Project Name: StockWise (Enterprise Retail Inventory & Reorder System)
-- Course:       INSY 8311 - Database Development with PL/SQL
-- Description:  Task 2 - Creates the PDB admin user (gyslain_admin) inside
--               the project PDB and grants the DBA role.
-- ============================================================================

-- Switch session into the project PDB
ALTER SESSION SET CONTAINER = tue_20251ima019_gyslain_sw_db;

-- Verify current container before creating the user
SHOW CON_NAME;

-- Create PDB admin user following lab convention (username: firstname_admin,
-- password: firstname in lowercase)
CREATE USER gyslain_admin IDENTIFIED BY gyslain;

-- Grant DBA role inside the PDB
GRANT DBA TO gyslain_admin;

-- Verify user creation and DBA role assignment
SELECT username, account_status, created
FROM dba_users
WHERE username = 'GYSLAIN_ADMIN';

SELECT grantee, granted_role, admin_option
FROM dba_role_privs
WHERE grantee = 'GYSLAIN_ADMIN';

-- Test direct connection as gyslain_admin (for Task 2 connection screenshot):
-- CONNECT gyslain_admin/gyslain@localhost:1521/tue_20251ima019_gyslain_sw_db
-- SHOW CON_NAME;
-- SHOW USER;