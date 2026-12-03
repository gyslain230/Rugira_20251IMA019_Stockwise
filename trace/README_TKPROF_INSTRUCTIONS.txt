StockWise Phase VI — TKPROF Generation Steps
============================================

1. Connect as GYSLAIN_ADMIN in TUE_20251IMA019_GYSLAIN_SW_DB.
2. Run Transaction 1 in trace/05_sql_trace_transactions.sql.
3. Open a fresh SQL session (or keep TRACEFILE_IDENTIFIER changed) and run Transaction 2.
4. Note the trace directory returned by:
       SELECT value FROM v$diag_info WHERE name = 'Diag Trace';
5. Run TKPROF from your OS terminal / Command Prompt:

   tkprof <diag_trace_dir>/<sid>_ora_*_SW_TX1_UNOPT.trc trace/tx1_tkprof.txt sys=no sort=prsela,exeela,fchela
   tkprof <diag_trace_dir>/<sid>_ora_*_SW_TX2_OPT.trc   trace/tx2_tkprof.txt sys=no sort=prsela,exeela,fchela

6. Commit trace/tx1_tkprof.txt and trace/tx2_tkprof.txt to your GitHub repo and copy the real
   Parse / Execute / Fetch counts and CPU / Elapsed times into docs/phase6_report.pdf (Question 4).
