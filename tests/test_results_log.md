# StockWise — Phase V Recorded Test Results Matrix

**Student:** Rugira Gyslain (`20251IMA019`)  
**Course:** INSY 8311 — Database Development with PL/SQL  
**Scripts Executed:** `tests/12_verify_compilation.sql`, `tests/13_test_functions.sql`, `tests/14_test_procedures.sql`, `tests/15_test_package_and_transactions.sql`  

> **How to complete after running in SQL Developer:** Run scripts `12`–`15`, verify every line prints `PASS` in Script Output, and confirm the **Actual Result / Status** column matches your Oracle PDB output before pushing to GitHub.

---

## 1. Compilation Verification (`tests/12_verify_compilation.sql`)

| Check ID | Target Check | Expected Result | Actual Result (Run in PDB) | Status |
| :--- | :--- | :--- | :--- | :---: |
| `TC-CMP-01` | `USER_OBJECTS` for all 10 Phase V objects (4 functions, 4 procedures, 1 package spec + 1 package body) | All 10 objects show `STATUS = 'VALID'` | `[Record after running 12_verify_compilation.sql]` | `[ ] PASS` |
| `TC-CMP-02` | `USER_ERRORS` count | `0` compilation errors | `[Record after running 12_verify_compilation.sql]` | `[ ] PASS` |
| `TC-CMP-03` | `USER_ARGUMENTS` mode audit | `IN`, `OUT`, and `IN OUT` parameters present | `[Record after running 12_verify_compilation.sql]` | `[ ] PASS` |

---

## 2. Standalone Functions (`tests/13_test_functions.sql`)

| Test ID | Subprogram | Category | Input Summary | Expected Result | Actual Result | Status |
| :--- | :--- | :--- | :--- | :--- | :--- | :---: |
| `TC-FN-01` | `fn_get_config_value` | Normal | `'REORDER_MULTIPLIER'` | Returns `3` | `[Verify output]` | `[ ] PASS` |
| `TC-FN-02` | `fn_get_config_value` | Edge | Unknown key with default `99` | Returns fallback `99` | `[Verify output]` | `[ ] PASS` |
| `TC-FN-03` | `fn_get_config_value` | Invalid | Unknown key, no default | Raises `ORA-20002` with clear message | `[Verify output]` | `[ ] PASS` |
| `TC-FN-04` | `fn_calc_reorder_qty` | Normal | Healthy SKU (`stock=100 > reorder=20`) | Returns `0` | `[Verify output]` | `[ ] PASS` |
| `TC-FN-05` | `fn_calc_reorder_qty` | Edge | Boundary SKU (`stock=20 == reorder=20`, `min_qty=50`) | Returns `50` | `[Verify output]` | `[ ] PASS` |
| `TC-FN-06` | `fn_calc_reorder_qty` | Normal | Critical SKU (`stock=5 <= safety=10`, `lead_time=7`) | Returns `90` (includes lead-time buffer) | `[Verify output]` | `[ ] PASS` |
| `TC-FN-07` | `fn_calc_reorder_qty` | Invalid | Inactive product (`is_active=0`) | Raises `ORA-20013` | `[Verify output]` | `[ ] PASS` |
| `TC-FN-08` | `fn_calc_reorder_qty` | Invalid | Negative `product_id = -5` | Raises `ORA-20011` | `[Verify output]` | `[ ] PASS` |
| `TC-FN-09` | `fn_validate_stock_availability` | Normal | Request `40` when stock is `100` | Returns `'AVAILABLE'` | `[Verify output]` | `[ ] PASS` |
| `TC-FN-10` | `fn_validate_stock_availability` | Edge | Exact depletion (`100` of `100`) | Returns `'AVAILABLE'` | `[Verify output]` | `[ ] PASS` |
| `TC-FN-11` | `fn_validate_stock_availability` | Edge | 1 unit over stock (`101` of `100`) | Returns `'INSUFFICIENT_STOCK'` | `[Verify output]` | `[ ] PASS` |
| `TC-FN-12` | `fn_validate_stock_availability` | Edge | Inactive SKU (`is_active=0`) | Returns `'INACTIVE_PRODUCT'` | `[Verify output]` | `[ ] PASS` |
| `TC-FN-13` | `fn_validate_stock_availability` | Edge | Non-existent `product_id = 99999999` | Returns `'NOT_FOUND'` | `[Verify output]` | `[ ] PASS` |
| `TC-FN-14` | `fn_validate_stock_availability` | Invalid | `requested_qty = 0` | Raises `ORA-20022` | `[Verify output]` | `[ ] PASS` |
| `TC-FN-15` | `fn_get_supplier_lead_time` | Normal | Product with active supplier (`lead_time=7`) | Returns `7` | `[Verify output]` | `[ ] PASS` |
| `TC-FN-16` | `fn_get_supplier_lead_time` | Edge | Product with `supplier_id IS NULL` | Raises `ORA-20033` | `[Verify output]` | `[ ] PASS` |
| `TC-FN-17` | `fn_get_supplier_lead_time` | Invalid | Product linked to inactive supplier | Raises `ORA-20034` | `[Verify output]` | `[ ] PASS` |

---

## 3. Standalone Procedures (`tests/14_test_procedures.sql`)

| Test ID | Subprogram | Category | Input Summary | Expected Result | Actual Result | Status |
| :--- | :--- | :--- | :--- | :--- | :--- | :---: |
| `TC-PR-01` | `prc_record_sale_item` | Normal | Sell `12` of `30` (crosses `reorder=20`) | Stock drops to `18`, audit logged, `PENDING` reorder auto-created | `[Verify output]` | `[ ] PASS` |
| `TC-PR-02` | `prc_record_sale_item` | Invalid | Duplicate SKU on same order | Raises `ORA-20107` (cleanly wraps `DUP_VAL_ON_INDEX`) | `[Verify output]` | `[ ] PASS` |
| `TC-PR-03` | `prc_record_sale_item` | Invalid | Oversell (`999` requested, `5` available) | Raises `ORA-20106`, transaction rolled back to savepoint | `[Verify output]` | `[ ] PASS` |
| `TC-PR-04` | `prc_record_sale_item` | Invalid | Target order has status `'CANCELLED'` | Raises `ORA-20103` | `[Verify output]` | `[ ] PASS` |
| `TC-PR-05` | `prc_approve_or_fulfill_reorder` | Invalid | Skip approval (`PENDING -> FULFILLED`) | Raises `ORA-20114` | `[Verify output]` | `[ ] PASS` |
| `TC-PR-06` | `prc_approve_or_fulfill_reorder` | Normal | Approve with `IN OUT qty = 75` | Status `'APPROVED'`, `approved_date` populated, returns `75` | `[Verify output]` | `[ ] PASS` |
| `TC-PR-07` | `prc_approve_or_fulfill_reorder` | Normal | Fulfill with `IN OUT qty = NULL` | Status `'FULFILLED'`, returns `75`, stock `18 -> 93`, audit logged | `[Verify output]` | `[ ] PASS` |
| `TC-PR-08` | `prc_approve_or_fulfill_reorder` | Edge | Attempt to cancel already `FULFILLED` reorder | Raises `ORA-20114` | `[Verify output]` | `[ ] PASS` |
| `TC-PR-09` | `prc_adjust_product_price` | Normal | `p_new_price = NULL`, `IN OUT p_change_pct = 10` on `20.00` | Price updated to `22.00`, returns `10%`, `PRICE_UPDATE` logged | `[Verify output]` | `[ ] PASS` |
| `TC-PR-10` | `prc_adjust_product_price` | Edge | Boundary `+50%` (`22.00 -> 33.00`, exact limit) | Succeeds; returns `50%` via `IN OUT` | `[Verify output]` | `[ ] PASS` |
| `TC-PR-11` | `prc_adjust_product_price` | Invalid | `+60%` swing (exceeds `MAX_PRICE_CHANGE_PCT = 50`) | Blocked with `ORA-20125`; price unchanged | `[Verify output]` | `[ ] PASS` |
| `TC-PR-12` | `prc_bulk_generate_reorders` | Normal | Batch limit `25` with low-stock SKUs present | Explicit cursor + `BULK COLLECT` + `FORALL` creates `>= 1` rows, `0` errors | `[Verify output]` | `[ ] PASS` |
| `TC-PR-13` | `prc_bulk_generate_reorders` | Edge | Immediate second sweep (idempotency check) | Scans `0`, creates `0` duplicates | `[Verify output]` | `[ ] PASS` |
| `TC-PR-14` | `prc_bulk_generate_reorders` | Invalid | `p_batch_limit = 0` | Raises `ORA-20131` | `[Verify output]` | `[ ] PASS` |

---

## 4. Package, Encapsulation & Atomic Rollback Proof (`tests/15_test_package_and_transactions.sql`)

| Test ID | Subprogram | Category | Input Summary | Expected Result | Actual Result | Status |
| :--- | :--- | :--- | :--- | :--- | :--- | :---: |
| `TC-PK-01` | `pkg_stockwise_ops.fn_get_stock_health` | Normal | Product with stock `50` (`> reorder 20`) | Returns `'HEALTHY'` | `[Verify output]` | `[ ] PASS` |
| `TC-PK-02` | `pkg_stockwise_ops.fn_get_stock_health` | Normal | Product with stock `3` (`<= safety 10`) | Returns `'CRITICAL'` | `[Verify output]` | `[ ] PASS` |
| `TC-PK-03` | `pkg_stockwise_ops.fn_calc_customer_ltv` | Normal | Existing registered customer | Returns non-negative lifetime GBP spend | `[Verify output]` | `[ ] PASS` |
| `TC-TX-01` | `pkg_stockwise_ops.prc_process_order_checkout` | **Rollback Proof** | 2-item cart: Item #1 valid (`qty=10`), Item #2 oversells (`qty=99` > `3`) | Raises `ORA-20203`; `ORDERS`, `ORDER_ITEMS`, `INVENTORY_AUDIT_LOG`, and Item #1 stock are **100% unchanged** | `[Verify output]` | `[ ] PASS` |
| `TC-PK-04` | `pkg_stockwise_ops.prc_process_order_checkout` | Normal | 2-item valid cart (`4*15 + 2*25`) | Order created (`COMPLETED`), total `= 110.00 GBP` | `[Verify output]` | `[ ] PASS` |
| `TC-PK-05` | `pkg_stockwise_ops.prc_deactivate_product` | Normal | Active product with open `PENDING` reorder | `is_active = 0`, pending reorder cancelled, audit entry written | `[Verify output]` | `[ ] PASS` |
| `TC-PK-06` | `pkg_stockwise_ops.prc_run_replenishment_sweep` | Normal | Packaged sweep (`limit=50`) | Executes cleanly and returns summary message | `[Verify output]` | `[ ] PASS` |
| `TC-PK-07` | `pkg_stockwise_ops.p_write_audit_entry` | **Encapsulation** | External dynamic call to private procedure | Blocked by Oracle with `PLS-00302` | `[Verify output]` | `[ ] PASS` |
