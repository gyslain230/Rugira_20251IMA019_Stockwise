# Phase VI Report — Advanced Programming and Auditing

- **Student Name:** Rugira Gyslain 
- **Student ID:** 20251IMA019
- **Course:** INSY 8311 — Database Development with PL/SQL
- **Instructor:** Eric Maniraguha
- **Group:** B
- **Project:** StockWise Inventory & Retail Management System
- **PDB Name:** `TUE_20251IMA019_GYSLAIN_SW_DB`
- **Schema Owner:** `GYSLAIN_ADMIN`

---

## 1. Holidays
`FN_CHECK_DML_RESTRICTION` defines the "upcoming month" using Oracle's `ADD_MONTHS(TRUNC(SYSDATE), 1)`, creating the rolling window `[TRUNC(SYSDATE), ADD_MONTHS(TRUNC(SYSDATE), 1)]`. Unlike manual string manipulation or `INTERVAL '1' MONTH` (which fails with `ORA-01839` on dates like January 31), `ADD_MONTHS` automatically clamps month-end dates (Jan 31 -> Feb 28/29 in leap years) and seamlessly rolls across year boundaries (e.g., Dec 3, 2026 -> Jan 3, 2027 captures both Boxing Day on Dec 26, 2026 and New Year's Day on Jan 1, 2027).

## 2. Triggers
Simple statement-level triggers are used on `CUSTOMERS`, `SUPPLIERS`, `ORDERS`, `ORDER_ITEMS`, and `REORDER_REQUESTS`, where a single date check before DML suffices. On `PRODUCTS`, however, we also count every affected row and query `PRODUCTS` post-DML to record catalog size in the audit summary. Implementing that inside a simple `FOR EACH ROW` trigger causes two problems: **`ORA-04091` (mutating table error)** when querying `PRODUCTS` mid-statement, and **audit log flooding** (logging one entry per modified row instead of one batch entry). A compound trigger (`TRG_CMP_PRODUCTS_DML_GUARD`) solves both by sharing state across `BEFORE STATEMENT`, `BEFORE EACH ROW`, and `AFTER STATEMENT` inside one atomic trigger.

## 3. Auditing
When a trigger raises `RAISE_APPLICATION_ERROR(-20001, ...)`, Oracle rolls back the entire triggering DML statement, including any normal `INSERT` executed inside the trigger. To ensure denied attempts are never lost, all triggers delegate logging to `PRC_LOG_DML_ATTEMPT`, which declares `PRAGMA AUTONOMOUS_TRANSACTION` and commits its own independent transaction. Thus, the blocked DML rolls back cleanly while the `DENIED` audit row remains permanently saved in `DML_AUDIT_LOG`. In addition, `TRG_DML_AUDIT_IMMUTABLE` enforces append-only integrity on `DML_AUDIT_LOG`.

## 4. Performance (SQL Trace & TKPROF)

Two equivalent 200-iteration workloads against the `ORDERS` table were traced using `SQL_TRACE = TRUE` and formatted with `TKPROF` (`sys=no sort=prsela,exeela,fchela`):
- **Transaction 1 (`orcl_ora_26268_SW_TX1_UNOPT.trc`):** Built SQL dynamically using string concatenation (`'... WHERE rownum <= ' || i`).
- **Transaction 2 (`orcl_ora_26268_SW_TX2_OPT.trc`):** Used a parameterized bind variable (`'... WHERE rownum <= :b_lim' USING i`).

Because the `SELECT` statements ran inside PL/SQL `EXECUTE IMMEDIATE`, TKPROF captures the outer PL/SQL block under **Non-Recursive Statements** and the 200 inner SQL queries under **Recursive Statements (depth 1)**:

| TKPROF Metric | Transaction 1 (`SW_TX1_UNOPT`) | Transaction 2 (`SW_TX2_OPT`) |
| :--- | :---: | :---: |
| **Unique SQL Statements in Session** | 205 | 3 |
| **Recursive Parse Count** | 202 | 1 |
| **Recursive Library Cache Misses (Hard Parses)** | 202 | 1 |
| **Recursive Parse CPU / Elapsed (s)** | 0.39 s / 0.39 s | 0.00 s / 0.00 s |
| **Recursive Execute Count** | 205 | 200 |
| **Recursive Execute CPU / Elapsed (s)** | 0.00 s / 0.01 s | 0.00 s / 0.00 s |
| **Recursive Fetch Count** | 206 | 200 |
| **Recursive Fetch CPU / Elapsed (s)** | 0.00 s / 0.02 s | 0.00 s / 0.00 s |
| **Outer PL/SQL Block CPU / Elapsed (s)** | 0.08 s / 0.08 s | 0.01 s / 0.01 s |

**Key Findings & Optimization Conclusions:**
1. **Hard-Parse Elimination:** Concatenating literal numbers in Transaction 1 generated **205 unique SQL statements** and **202 library cache misses**, spending **0.39 seconds** purely on hard parsing. Parameterizing with `:b_lim` in Transaction 2 reduced parsing to **1 parse and 200 executions** of a single shared cursor (`SQL ID: d8pxdhmcyj4fk`), cutting parse time to **0.00 s** and making the outer PL/SQL block **8x faster** (0.08 s → 0.01 s).
2. **Execution Plan Stability:** In Transaction 1, Oracle switched execution plans mid-loop depending on literal cardinality (`IDX_ORDERS_STATUS_DATE` for `rownum <= 181` vs. `PK_ORDERS` for `rownum >= 182`). Bind variables in Transaction 2 locked in a single consistent execution plan (`Plan Hash: 3090484321`).
3. **Recommended Changes:** Enforce bind variables across all dynamic PL/SQL and application queries, replace row-by-row PL/SQL loops with set-based SQL or `BULK COLLECT`/`FORALL`, and maintain targeted composite indexes (such as `IDX_ORDERS_STATUS_DATE`) so aggregate queries resolve via index fast full scans without full table scans.

## 5. Access Control
Access is enforced using Role-Based Access Control (RBAC) and Least Privilege:
- `GYSLAIN_ADMIN`: Schema owner with full DDL/DML and administrative rights.
- `SW_VIEWER` (`ROLE_SW_READONLY`): `SELECT`-only on `PRODUCTS`, `CUSTOMERS`, and `ORDERS`; denied all DML (`ORA-01031`) and all audit table access (`ORA-00942`).
- `SW_CLERK` (`ROLE_SW_CLERK`): `SELECT`, `INSERT`, `UPDATE` on operational tables (still governed by weekday/holiday triggers); no `DELETE` and no access to `HOLIDAYS` or `DML_AUDIT_LOG`.
- `SW_AUDITOR` (`ROLE_SW_AUDITOR`): `SELECT`-only on `DML_AUDIT_LOG`, `INVENTORY_AUDIT_LOG`, and `HOLIDAYS`.
- `DML_AUDIT_LOG` is further protected by `TRG_DML_AUDIT_IMMUTABLE` against `UPDATE` and `DELETE`.

## 6. SQL Injection
- **Where it could happen:** Any dynamic SQL statement built via string concatenation (`EXECUTE IMMEDIATE` or `OPEN cur FOR ... || user_input`), demonstrated in `PRC_FIND_HOLIDAY_VULN`.
- **How it was tested:** Calling `PRC_FIND_HOLIDAY_VULN(''' OR ''1''=''1')` bypassed the `WHERE` predicate and returned every row in `HOLIDAYS`.
- **How it was prevented:** `PRC_FIND_HOLIDAY_SAFE` applies defense-in-depth: input validation rejecting SQL metacharacters (`--`, `;`, `/*`, `OR`, `UNION`) and excessive length (`ORA-20050`), paired with parameterized **bind variables** (`USING p_name_input`) so Oracle separates SQL syntax from user data.

## 7. Testing
To test weekend and holiday behavior on a normal weekday without altering instance-wide `FIXED_DATE`, we created an admin-restricted session test hook (`PKG_DML_GUARD.SET_TEST_DATE`), defaulting to `SYSDATE` whenever cleared:
- **Weekday denial:** Tested against real `SYSDATE` (`clear_test_date`).
- **Weekend allowance:** Simulated Saturday `2026-12-05`.
- **Holiday denial:** Simulated **Saturday `2026-12-26` (Boxing Day)** — specifically choosing a weekend holiday to prove the holiday check itself blocked the DML rather than the weekday rule.

## 8. Feedback
- **What worked well:** Combining `PRAGMA AUTONOMOUS_TRANSACTION` with a centralized enforcement helper made auditing consistent across all 6 core tables, and TKPROF made hard-parse overhead immediately measurable.
- **What was difficult:** Designing a clean date-testing approach that does not weaken production security, and verifying PDB privileges for `SQL_TRACE` and role creation.
- **What I would improve with more time:** Adding Oracle Unified Auditing policies, Virtual Private Database (VPD) row-level security, and automated unit testing with utPLSQL.

---

## Appendix — Screenshot Evidence

### 1. Weekday DML Denied (`queries/07_phase6_verification_tests.sql` — Test 1)
![Weekday DML Denied](../screenshots/phase_6/test_1.png)

### 2. Weekend Insert Allowed (`queries/07_phase6_verification_tests.sql` — Test 2)
![Weekend Insert Allowed](../screenshots/phase_6/test_2.png)

### 3. Public Holiday Insert Denied (`queries/07_phase6_verification_tests.sql` — Test 3)
![Holiday Insert Denied](../screenshots/phase_6/test_3.png)

### 4. DML Audit Log Entries (`queries/06_audit_log_queries.sql`)
![Audit Log Entries](../screenshots/phase_6/06_audit_log_queries.png)

### 5. SQL Trace & TKPROF Comparison (`trace/tx1_tkprof.txt` vs. `trace/tx2_tkprof.txt`)
![TKPROF Comparison](../screenshots/phase_6/tx1_and_tx2_tkprof.png)

### 6. SQL Injection Attempt Blocked (`queries/07_phase6_verification_tests.sql` — Test 6)
![SQL Injection Blocked](../screenshots/phase_6/test_6.png)

### 7. Unauthorized User Blocked (`queries/07_phase6_verification_tests.sql` — Test 7 as `SW_VIEWER`)
![Unauthorized User Blocked](../screenshots/phase_6/test_7.png)

### 8. Trigger Compilation & Enabled Status (`plsql/triggers/03_triggers_simple_and_compound.sql`)
![Triggers Valid Status](../screenshots/phase_6/08_triggers_valid_status.png)