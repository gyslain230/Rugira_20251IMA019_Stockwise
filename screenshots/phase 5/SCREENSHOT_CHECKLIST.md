# Phase V Screenshot & Execution Checklist

Run all scripts in exact numerical order while connected to your Phase III Pluggable Database (PDB) in Oracle SQL Developer (`F5` / Run Script). Make sure `SHOW CON_NAME;` output is visible in every screenshot!

## Execution Order
1. `plsql/00_setup_config.sql`
2. `plsql/functions/01_fn_get_config_value.sql`
3. `plsql/functions/02_fn_calc_reorder_qty.sql`
4. `plsql/functions/03_fn_validate_stock_availability.sql`
5. `plsql/functions/04_fn_get_supplier_lead_time.sql`
6. `plsql/procedures/05_prc_record_sale_item.sql`
7. `plsql/procedures/06_prc_approve_or_fulfill_reorder.sql`
8. `plsql/procedures/07_prc_adjust_product_price.sql`
9. `plsql/procedures/08_prc_bulk_generate_reorders.sql`
10. `plsql/packages/09_pkg_stockwise_ops_spec.sql`
11. `plsql/packages/10_pkg_stockwise_ops_body.sql`
12. `tests/12_verify_compilation.sql`
13. `tests/13_test_functions.sql`
14. `tests/14_test_procedures.sql`
15. `tests/15_test_package_and_transactions.sql`
16. `plsql/analytics/01_product_revenue_ranking.sql` through `05_inventory_value_ntile_abc.sql`

## Required Screenshots to Save in `screenshots/`
1. `01_config_and_compilation_valid.png` — Output of `00_setup_config.sql` and `tests/12_verify_compilation.sql` showing PDB name, all 10 PL/SQL objects `VALID`, `0` rows in `USER_ERRORS`, and `IN`/`OUT`/`IN OUT` arguments.
2. `02_functions_test_results.png` — Output of `tests/13_test_functions.sql` showing `TC-FN-01` through `TC-FN-17` all `[PASS]` plus the SQL `SELECT` calling the functions directly on live `PRODUCTS` rows.
3. `03_procedures_and_bulk_tests.png` — Output of `tests/14_test_procedures.sql` showing `TC-PR-01` through `TC-PR-14` all `[PASS]`, including `IN OUT` adjustments and explicit cursor + `BULK COLLECT` + `FORALL` results.
4. `04_package_rollback_and_private_test.png` — Output of `tests/15_test_package_and_transactions.sql` showing `TC-TX-01` (atomic partial-failure rollback proof with before/after counts unchanged) and `TC-PK-07` (`PLS-00302` private helper protection).
5. `05_window_analytics_ranking_and_mom.png` — Outputs of `01_product_revenue_ranking.sql` (`ROW_NUMBER`/`RANK`/`DENSE_RANK`) and `02_monthly_sales_mom_lag.sql` (`LAG` MoM variance/growth).
6. `06_window_analytics_running_lead_ntile.png` — Outputs of `03_country_running_revenue_total.sql` (`SUM OVER` / 3-mo avg), `04_customer_purchase_intervals_lead.sql` (`LEAD`/`LAG`), and `05_inventory_value_ntile_abc.sql` (`NTILE(4)`).
