-- ============================================================================
-- File:         database/setup/01_create_pdb.sql
-- Student Name: Rugira Gyslain
-- Student ID:   20251IMA019
-- Group:        Group A (tue)
-- Project Name: StockWise (Enterprise Retail Inventory & Reorder System)
-- Course:       INSY 8311 - Database Development with PL/SQL
-- Description:  Task 1 - Creates the Pluggable Database (PDB), opens it in
--               READ WRITE mode, and saves its state for automatic startup.
-- ============================================================================

-- Ensure execution starts from the CDB root container
ALTER SESSION SET CONTAINER = CDB$ROOT;

-- Create the PDB (29 characters: obeys <= 30 char limit, lowercase & underscores)
-- Note: A temporary seed admin (pdb_seed_admin) is supplied here so that
-- gyslain_admin can be cleanly created and configured in 02_create_user.sql.
CREATE PLUGGABLE DATABASE tue_20251ima019_gyslain_sw_db
    ADMIN USER pdb_seed_admin IDENTIFIED BY SeedAdmin123
    ROLES = (DBA)
   

-- Open the newly created PDB in READ WRITE mode
ALTER PLUGGABLE DATABASE tue_20251ima019_gyslain_sw_db OPEN READ WRITE;

-- Save the PDB state so it automatically opens after every CDB restart
ALTER PLUGGABLE DATABASE tue_20251ima019_gyslain_sw_db SAVE STATE;

-- Confirm PDB status and saved state
SELECT con_id, name, open_mode
FROM v$pdbs
WHERE name = 'TUE_20251IMA019_GYSLAIN_SW_DB';

SELECT con_name, instance_name, state
FROM dba_pdb_saved_states
WHERE con_name = 'TUE_20251IMA019_GYSLAIN_SW_DB';