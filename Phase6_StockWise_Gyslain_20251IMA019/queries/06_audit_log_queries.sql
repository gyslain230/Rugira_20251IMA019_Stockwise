/*
 * Author      : Rugira Gyslain
 * Student ID  : 20251IMA019
 * Group       : B
 * Project     : StockWise Inventory & Retail Management System (TUE_20251IMA019_GYSLAIN_SW_DB)
 * File        : queries/06_audit_log_queries.sql
 * Description : Operational and security audit queries against DML_AUDIT_LOG.
 */

-- 1. Full chronological audit trail (shows PDB context for screenshot evidence)
SELECT SYS_CONTEXT('USERENV', 'CON_NAME') AS pdb_name,
       audit_id,
       db_user,
       TO_CHAR(action_timestamp, 'YYYY-MM-DD HH24:MI:SS') AS attempt_time,
       TO_CHAR(evaluated_date, 'YYYY-MM-DD (DY)') AS eval_day,
       table_name,
       operation,
       result,
       rows_affected,
       reason
FROM dml_audit_log
ORDER BY audit_id DESC;

-- 2. Summary of ALLOWED vs DENIED attempts per table and operation
SELECT table_name,
       operation,
       result,
       COUNT(*) AS attempt_count
FROM dml_audit_log
GROUP BY table_name, operation, result
ORDER BY table_name, operation, result;

-- 3. Denied attempts only (security incident review)
SELECT audit_id, db_user, table_name, operation,
       TO_CHAR(action_timestamp, 'YYYY-MM-DD HH24:MI:SS') AS attempt_time,
       reason
FROM dml_audit_log
WHERE result = 'DENIED'
ORDER BY audit_id DESC;
