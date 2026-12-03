Phase VI Required Screenshots Checklist
=======================================
IMPORTANT: Every screenshot must visibly show your PDB name: TUE_20251IMA019_GYSLAIN_SW_DB

[ ] 01_weekday_dml_denied.png       -> INSERT, UPDATE, and DELETE on a weekday denied with clear ORA-20001 message
[ ] 02_weekend_insert_allowed.png   -> INSERT on a simulated weekend (2026-12-05) succeeds
[ ] 03_holiday_insert_denied.png    -> INSERT on a weekend holiday (2026-12-26 Boxing Day) denied with clear message
[ ] 04_audit_log_entries.png        -> DML_AUDIT_LOG showing both ALLOWED and DENIED rows with db_user name
[ ] 05_tkprof_tx1_and_tx2.png       -> Side-by-side or individual views of trace/tx1_tkprof.txt and trace/tx2_tkprof.txt
[ ] 06_sql_injection_blocked.png    -> PRC_FIND_HOLIDAY_VULN exploited vs. PRC_FIND_HOLIDAY_SAFE blocked (ORA-20050)
[ ] 07_unauthorized_user_blocked.png-> SW_VIEWER attempting DELETE/audit read blocked (ORA-01031 / ORA-00942)
[ ] 08_triggers_valid_status.png    -> USER_TRIGGERS showing all 6 DML triggers + audit immutability trigger ENABLED/VALID
