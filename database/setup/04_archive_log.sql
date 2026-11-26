-- ============================================================================
-- File:         database/setup/04_archive_log.sql
-- Student Name: Rugira Gyslain
-- Student ID:   20251IMA019
-- Group:        Group A (tue)
-- Project Name: StockWise (Enterprise Retail Inventory & Reorder System)
-- Course:       INSY 8311 - Database Development with PL/SQL
-- Description:  Task 4 - Checks CDB archive log mode, explains why archive
--               logging is scoped to the CDB rather than a single PDB, and
--               provides the local-only steps to enable ARCHIVELOG mode.
-- ============================================================================

-- ARCHIVELOG Scope Explanation (CDB vs. PDB):
-- In Oracle Multitenant architecture, all Pluggable Databases (PDBs) within a
-- Container Database (CDB) share a single set of online redo log files and
-- control files managed exclusively at the CDB root (CDB$ROOT) level. Because
-- redo generation and log archiving operate instance-wide across the entire
-- CDB, ARCHIVELOG mode cannot be enabled for a single PDB independently and
-- requires SYSDBA privileges plus a full CDB shutdown and mount restart.

-- Step 1: Connect to CDB$ROOT and check the current archive log mode
ALTER SESSION SET CONTAINER = CDB$ROOT;

ARCHIVE LOG LIST;

SELECT name AS cdb_name, log_mode, open_mode
FROM v$database;

-- ============================================================================
-- Step 2: LOCAL INSTALLATION ONLY (DO NOT RUN ON SHARED LAB SERVER)
-- Uncomment and execute the commands below only on your personal local Oracle
-- instance if log_mode is currently NOARCHIVELOG:
-- ============================================================================
/*
SHUTDOWN IMMEDIATE;
STARTUP MOUNT;
ALTER DATABASE ARCHIVELOG;
ALTER DATABASE OPEN;
ALTER PLUGGABLE DATABASE ALL OPEN;

-- Re-verify ARCHIVELOG mode is now active
ARCHIVE LOG LIST;
SELECT name AS cdb_name, log_mode, open_mode FROM v$database;
*/