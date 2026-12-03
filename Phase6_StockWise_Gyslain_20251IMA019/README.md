# StockWise — Phase VI: Advanced Programming and Auditing

- **PDB:** `TUE_20251IMA019_GYSLAIN_SW_DB`
- **Owner:** `GYSLAIN_ADMIN`
- **Student ID:** `20251IMA019`

## Execution Order
1. Update `[Full Name]` and `[Group A/B/C/D]` in the header comments of each `.sql` file.
2. Run `plsql/triggers/01_tables_and_audit.sql` as `GYSLAIN_ADMIN`.
3. Run `plsql/triggers/02_pkg_and_fn_dml_guard.sql` as `GYSLAIN_ADMIN`.
4. Run `plsql/triggers/03_triggers_simple_and_compound.sql` as `GYSLAIN_ADMIN`.
5. Run `plsql/triggers/04_security_rbac_and_sqli.sql` (Part A as `SYSDBA`, Parts B–C as `GYSLAIN_ADMIN`).
6. Run `trace/05_sql_trace_transactions.sql` and follow `trace/README_TKPROF_INSTRUCTIONS.txt` to generate `tx1_tkprof.txt` and `tx2_tkprof.txt`.
7. Run `queries/07_phase6_verification_tests.sql` and `queries/06_audit_log_queries.sql` and capture all required screenshots in `screenshots/`.
8. Complete `docs/phase6_report_draft.md` with your live TKPROF numbers and screenshots, and export it as `docs/phase6_report.pdf`.
