-- ============================================================================
-- File:         database/setup/05_verify.sql
-- Student Name: Rugira Gyslain
-- Student ID:   20251IMA019
-- Group:        Group A (TUE)
-- Project Name: StockWise (Enterprise Retail Inventory & Reorder System)
-- Course:       INSY 8311 - Database Development with PL/SQL
-- Description:  Task 5 & Task 6 - Configures EM Express HTTPS port 5519 and
--               executes verification queries confirming PDB state, admin user
--               tablespaces/quotas, tablespace sizes/autoextend/maxsizes, and
--               CDB archive log mode, spooling output for repository submission.
-- ============================================================================

SET LINESIZE 200
SET PAGESIZE 100
COLUMN pdb_name FORMAT A32
COLUMN username FORMAT A18
COLUMN default_tablespace FORMAT A18
COLUMN temporary_tablespace FORMAT A18
COLUMN tablespace_name FORMAT A18
COLUMN file_name FORMAT A65
COLUMN autoextensible FORMAT A14
COLUMN cdb_name FORMAT A12
COLUMN log_mode FORMAT A15
COLUMN verification_time FORMAT A32

-- Spool verification results to screenshots/phase3_verification_output.txt
SPOOL screenshots/phase3_verification_output.txt

-- Timestamp, current user, and container evidence
SELECT USER AS executed_by,
       SYS_CONTEXT('USERENV', 'CON_NAME') AS starting_container,
       TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS TZH:TZM') AS verification_time
FROM dual;

-- ----------------------------------------------------------------------------
-- CHECK 1: Confirm the PDB exists, is OPEN (READ WRITE), and state is SAVED
-- ----------------------------------------------------------------------------
ALTER SESSION SET CONTAINER = CDB$ROOT;

SELECT con_id, name AS pdb_name, open_mode, restricted
FROM v$pdbs
WHERE name = 'TUE_20251IMA019_GYSLAIN_SW_DB';

SELECT con_name AS pdb_name, instance_name, state
FROM dba_pdb_saved_states
WHERE con_name = 'TUE_20251IMA019_GYSLAIN_SW_DB';

-- ----------------------------------------------------------------------------
-- CHECK 4 (CDB Level): Confirm the archive log mode of the database
-- ----------------------------------------------------------------------------
SELECT name AS cdb_name, log_mode, open_mode
FROM v$database;

ARCHIVE LOG LIST;

-- Switch into project PDB for user, tablespace, and EM Express verification
ALTER SESSION SET CONTAINER = tue_20251ima019_gyslain_sw_db;

-- Configure and confirm Enterprise Manager Express HTTPS port 5519 (Task 5)
EXEC DBMS_XDB_CONFIG.SETHTTPSPORT(5519);
SELECT DBMS_XDB_CONFIG.GETHTTPSPORT() AS em_express_https_port FROM dual;

-- ----------------------------------------------------------------------------
-- CHECK 2: Confirm admin user's default & temporary tablespaces and quotas
-- ----------------------------------------------------------------------------
SELECT username,
       account_status,
       default_tablespace,
       temporary_tablespace,
       created
FROM dba_users
WHERE username = 'GYSLAIN_ADMIN';

SELECT username,
       tablespace_name,
       CASE WHEN max_bytes = -1 THEN 'UNLIMITED'
            ELSE TO_CHAR(ROUND(max_bytes / 1024 / 1024, 2)) || ' MB'
       END AS quota_limit
FROM dba_ts_quotas
WHERE username = 'GYSLAIN_ADMIN';

-- ----------------------------------------------------------------------------
-- CHECK 3: Confirm each tablespace with initial size, autoextend, and max size
-- ----------------------------------------------------------------------------
SELECT d.tablespace_name,
       t.contents,
       t.status,
       ROUND(d.bytes / 1024 / 1024, 2) AS current_size_mb,
       d.autoextensible,
       ROUND((d.increment_by * t.block_size) / 1024 / 1024, 2) AS next_ext_mb,
       ROUND(d.maxbytes / 1024 / 1024, 2) AS max_size_mb,
       d.file_name
FROM dba_data_files d
JOIN dba_tablespaces t ON d.tablespace_name = t.tablespace_name
WHERE d.tablespace_name IN ('STOCKWISE_DATA', 'STOCKWISE_IDX')
UNION ALL
SELECT f.tablespace_name,
       t.contents,
       t.status,
       ROUND(f.bytes / 1024 / 1024, 2) AS current_size_mb,
       f.autoextensible,
       ROUND((f.increment_by * t.block_size) / 1024 / 1024, 2) AS next_ext_mb,
       ROUND(f.maxbytes / 1024 / 1024, 2) AS max_size_mb,
       f.file_name
FROM dba_temp_files f
JOIN dba_tablespaces t ON f.tablespace_name = t.tablespace_name
WHERE f.tablespace_name = 'STOCKWISE_TEMP'
ORDER BY tablespace_name;

SPOOL OFF