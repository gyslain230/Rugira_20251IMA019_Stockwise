-- ============================================================================
-- File:         database/setup/03_tablespaces.sql
-- Student Name: Rugira Gyslain
-- Student ID:   20251IMA019
-- Group:        Group A (tue)
-- Project Name: StockWise (Enterprise Retail Inventory & Reorder System)
-- Course:       INSY 8311 - Database Development with PL/SQL
-- Description:  Task 3 - Creates data, index, and temporary tablespaces with
--               exact initial sizes, autoextend increments, and max sizes,
--               then assigns defaults and unlimited quotas to gyslain_admin.
-- ============================================================================

-- Switch session into the project PDB
ALTER SESSION SET CONTAINER = tue_20251ima019_gyslain_sw_db;

-- 1. Data tablespace: 100M initial, AUTOEXTEND ON NEXT 10M MAXSIZE 1G
CREATE TABLESPACE stockwise_data
    DATAFILE 'C:\app\oracle\oradata\ORCL\tue_20251ima019_gyslain_sw_db\stockwise_data01.dbf'
    SIZE 100M
    AUTOEXTEND ON NEXT 10M MAXSIZE 1G
    EXTENT MANAGEMENT LOCAL
    SEGMENT SPACE MANAGEMENT AUTO;

-- 2. Index tablespace: 50M initial, AUTOEXTEND ON NEXT 10M MAXSIZE 500M
CREATE TABLESPACE stockwise_idx
    DATAFILE 'C:\app\oracle\oradata\ORCL\tue_20251ima019_gyslain_sw_db\stockwise_idx01.dbf'
    SIZE 50M
    AUTOEXTEND ON NEXT 10M MAXSIZE 500M
    EXTENT MANAGEMENT LOCAL
    SEGMENT SPACE MANAGEMENT AUTO;

-- 3. Temporary tablespace: 50M initial, AUTOEXTEND ON NEXT 10M MAXSIZE 500M
CREATE TEMPORARY TABLESPACE stockwise_temp
    TEMPFILE 'C:\app\oracle\oradata\ORCL\tue_20251ima019_gyslain_sw_db\stockwise_temp01.dbf'
    SIZE 50M
    AUTOEXTEND ON NEXT 10M MAXSIZE 500M
    EXTENT MANAGEMENT LOCAL;

-- 4. Assign default & temporary tablespaces and unlimited quotas to gyslain_admin
ALTER USER gyslain_admin
    DEFAULT TABLESPACE stockwise_data
    TEMPORARY TABLESPACE stockwise_temp
    QUOTA UNLIMITED ON stockwise_data
    QUOTA UNLIMITED ON stockwise_idx;

-- Confirm user defaults and quotas
SELECT username, default_tablespace, temporary_tablespace
FROM dba_users
WHERE username = 'GYSLAIN_ADMIN';

SELECT username, tablespace_name, max_bytes
FROM dba_ts_quotas
WHERE username = 'GYSLAIN_ADMIN';