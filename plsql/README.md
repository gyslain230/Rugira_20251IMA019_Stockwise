# StockWise — Phase V PL/SQL Development Design Documentation

**Course:** INSY 8311 — Database Development with PL/SQL  
**Instructor:** Eric Maniraguha  
**Student:** Rugira Gyslain (`20251IMA019`)  
**Group:** Group `[A/B/C/D - UPDATE WITH YOUR GROUP]`  
**Project:** StockWise: Multi-Branch Retail Inventory & Automated Reorder System  

---

## Architecture & Script Execution Order

Run all scripts inside your Phase III Pluggable Database (PDB) in strict numerical order (`SET DEFINE OFF;` and `SHOW CON_NAME;` are included in every script):

1. `plsql/00_setup_config.sql` — Creates `STOCKWISE_CONFIG` lookup table for dynamic business rules.
2. `plsql/functions/01_fn_get_config_value.sql` — Lookup function for dynamic parameters.
3. `plsql/functions/02_fn_calc_reorder_qty.sql` — Calculation function for optimal replenishment quantity.
4. `plsql/functions/03_fn_validate_stock_availability.sql` — Validation function for pre-sale stock checks.
5. `plsql/functions/04_fn_get_supplier_lead_time.sql` — Lookup function for active supplier lead times.
6. `plsql/procedures/05_prc_record_sale_item.sql` — Records a sale line item, deducts stock, audits, and auto-reorders.
7. `plsql/procedures/06_prc_approve_or_fulfill_reorder.sql` — Requisition workflow (`PENDING -> APPROVED -> FULFILLED/CANCELLED`) with `IN OUT` quantity adjustment.
8. `plsql/procedures/07_prc_adjust_product_price.sql` — Safe price updates with configurable max-swing guardrails and `IN OUT` percentage calculation.
9. `plsql/procedures/08_prc_bulk_generate_reorders.sql` — Batch replenishment engine using explicit cursor, `BULK COLLECT LIMIT`, and `FORALL SAVE EXCEPTIONS`.
10. `plsql/packages/09_pkg_stockwise_ops_spec.sql` — Cohesive `pkg_stockwise_ops` public API specification.
11. `plsql/packages/10_pkg_stockwise_ops_body.sql` — Package body with hidden private helpers (`p_write_audit_entry`, `f_has_pending_reorder`).
12. `plsql/analytics/01_product_revenue_ranking.sql` through `05_inventory_value_ntile_abc.sql` — 5 window-function analytical queries.
13. `tests/12_verify_compilation.sql` through `tests/15_test_package_and_transactions.sql` — Compilation audit and full Normal / Edge / Invalid / Rollback test suites.

---

## Design Questions (Answered for StockWise)

### 1. Which business problem does each of your procedures and functions solve, and why should that logic live in the database rather than in the application?

| Object | Type | Business Problem Solved in StockWise |
| :--- | :--- | :--- |
| `fn_get_config_value` | Lookup Function | Centralizes adjustable business thresholds (`REORDER_MULTIPLIER`, `MIN_REORDER_QTY`, `MAX_PRICE_CHANGE_PCT`, `BULK_FETCH_LIMIT`) in `STOCKWISE_CONFIG` so no script hardcodes magic numbers. |
| `fn_calc_reorder_qty` | Calculation Function | Calculates exact replenishment order quantity from live stock, `reorder_level`, `safety_stock`, and supplier `lead_time_days`, preventing under-ordering during long supplier lead times or over-ordering when stock is healthy. |
| `fn_validate_stock_availability` | Validation Function | Pre-validates whether a SKU exists, is active, and holds enough stock before a POS checkout attempts to sell it, eliminating overselling errors. |
| `fn_get_supplier_lead_time` | Lookup Function | Retrieves the active vendor's delivery window for a SKU while guarding against unassigned (`NULL`) or retired (`is_active = 0`) suppliers. |
| `prc_record_sale_item` | Procedure (`IN`, `OUT`) | Atomically locks the product row (`FOR UPDATE`), records the `ORDER_ITEMS` line, deducts `PRODUCTS.current_stock_level`, updates `ORDERS.total_amount`, logs a `SALE_DEDUCTION` audit entry, and auto-raises a `PENDING` reorder if stock crosses `reorder_level`. |
| `prc_approve_or_fulfill_reorder` | Procedure (`IN`, `IN OUT`, `OUT`) | Enforces valid procurement transitions (`PENDING -> APPROVED -> FULFILLED` or `CANCELLED`), allows purchasing officers to revise order quantity via an `IN OUT` parameter, and credits received stock + logs `RESTOCK_RECEIPT` upon fulfillment. |
| `prc_adjust_product_price` | Procedure (`IN`, `IN OUT`, `OUT`) | Prevents fat-finger pricing disasters (e.g., typing `2.00` instead of `20.00`) by blocking single-step price swings beyond `MAX_PRICE_CHANGE_PCT` and writing an immutable `PRICE_UPDATE` audit entry. |
| `prc_bulk_generate_reorders` | Procedure (`IN`, `OUT`, Bulk Cursor) | Nightly/batch sweep scanning thousands of SKUs for low-stock items lacking open requisitions, generating all needed `PENDING` reorders in bulk without row-by-row context-switching overhead. |
| `pkg_stockwise_ops` | Package (Spec + Body) | Groups multi-item atomic POS checkout (`prc_process_order_checkout`), SKU soft-retirement (`prc_deactivate_product`), stock health classification (`fn_get_stock_health`), customer LTV (`fn_calc_customer_ltv`), and replenishment sweeps while encapsulating sensitive helpers (`p_write_audit_entry`, `f_has_pending_reorder`). |

**Why this logic belongs in the Oracle database rather than the application:**
1. **Multi-channel consistency:** StockWise serves POS checkout terminals, back-office procurement screens, batch replenishment jobs, and BI tools simultaneously. Keeping rules inside Oracle guarantees every channel enforces identical stock locks, audit logging, and pricing guardrails—even if a user connects via SQL Developer or an ETL script.
2. **Concurrency and data integrity:** Placing `SELECT ... FOR UPDATE`, stock deduction, order total reconciliation, and audit logging inside a single PL/SQL unit prevents race conditions (two cashiers selling the last 3 units simultaneously) and eliminates network round-trips between steps.
3. **Security & Encapsulation:** Private package procedures (`p_write_audit_entry`) prevent applications from bypassing or forging compliance entries in `INVENTORY_AUDIT_LOG`.

---

### 2. How will your code keep working if the data type or size of a column changes later?

Every procedure, function, package, cursor record, and collection anchors its parameters and local variables directly to the underlying table metadata using **`%TYPE`** and **`%ROWTYPE`** instead of hardcoded scalar declarations:
- Parameters use anchored column types such as `products.product_id%TYPE`, `products.unit_price%TYPE`, `orders.invoice_number%TYPE`, and `reorder_requests.status%TYPE`.
- Row-level fetches use `v_prod_rec products%ROWTYPE;` and `v_req reorder_requests%ROWTYPE;`.
- Bulk collections anchor element types to columns (`TYPE t_prod_id_tab IS TABLE OF products.product_id%TYPE INDEX BY PLS_INTEGER;`).

If a future business change widens `PRODUCTS.stock_code` from `VARCHAR2(30)` to `VARCHAR2(60)`, expands `ORDERS.total_amount` from `NUMBER(12,2)` to `NUMBER(15,2)`, or lengthens `REORDER_REQUESTS.status`, Oracle automatically marks dependent PL/SQL units for revalidation and recompiles them cleanly with the new precision—requiring zero manual code edits and preventing `ORA-06502` numeric/value overflow bugs.

---

### 3. Which values in your code might change in the future, and how will you avoid writing them directly into the code?

Five operational policy values in StockWise are expected to evolve as retail volume and supplier contracts change:
1. `REORDER_MULTIPLIER` (currently `3`) — Target stock multiple above `reorder_level`.
2. `MIN_REORDER_QTY` (currently `50`) — Minimum economic order quantity per vendor purchase order.
3. `MAX_PRICE_CHANGE_PCT` (currently `50`) — Maximum permitted single-step price change percentage.
4. `BULK_FETCH_LIMIT` (currently `100`) — Optimal PGA batch size for `BULK COLLECT LIMIT`.
5. `LEAD_TIME_WEIGHT_UNITS` (currently `5`) — Extra buffer units per supplier lead-time day during critical stockouts.

**How hardcoding is avoided:**
- All five dynamic thresholds live as rows in **`STOCKWISE_CONFIG`** (`plsql/00_setup_config.sql`) and are read at runtime through `fn_get_config_value(...)`. Management can adjust `MAX_PRICE_CHANGE_PCT` from `50` to `25` via a single `UPDATE` statement without touching or recompiling any PL/SQL code.
- Fixed domain strings (`'PENDING'`, `'COMPLETED'`, `'CANCELLED'`, `'SALE_DEDUCTION'`, `'RESTOCK_RECEIPT'`, `'MANUAL_ADJUSTMENT'`) are centralized once as `CONSTANT` declarations in `pkg_stockwise_ops` specification so no string literal is duplicated across subprograms.

---

### 4. Which Oracle errors can each subprogram raise, and how will you turn them into messages a user can understand?

Every subprogram catches both **predefined Oracle exceptions** (`NO_DATA_FOUND`, `TOO_MANY_ROWS`, `DUP_VAL_ON_INDEX`) and **domain-specific user-defined exceptions** (plus `ORA-24381` via `PRAGMA EXCEPTION_INIT` for `FORALL SAVE EXCEPTIONS`), translating cryptic Oracle errors into clear, actionable `RAISE_APPLICATION_ERROR` messages across reserved ranges:

| Error Code Range | Source Subprograms | Example Oracle / Business Failure Translated | User-Friendly Message Returned |
| :--- | :--- | :--- | :--- |
| `-20001` to `-20034` | Standalone Functions (`01`–`04`) | `NO_DATA_FOUND`, `NULL`/negative ID, inactive SKU, unassigned/inactive vendor | `"Lead-time lookup error: product_id 1042 has no assigned supplier."` |
| `-20101` to `-20107` | `prc_record_sale_item` | `NO_DATA_FOUND`, `DUP_VAL_ON_INDEX` (`ORA-00001`), cancelled order, overselling | `"Sale item rejected: insufficient stock for product_id 1005 (requested=20, available=5)."` |
| `-20111` to `-20114` | `prc_approve_or_fulfill_reorder` | Illegal state jump (`PENDING -> FULFILLED`), non-positive qty, missing ID | `"Reorder workflow error: illegal transition from 'PENDING' to 'FULFILLED'."` |
| `-20121` to `-20125` | `prc_adjust_product_price` | Price `<= 0`, inactive product, swing `> MAX_PRICE_CHANGE_PCT` | `"Price adjustment blocked: change of 60% exceeds configured maximum single-step limit (+/-50%)."` |
| `-20131` & `-24381` | `prc_bulk_generate_reorders` | Invalid batch limit (`<= 0`), per-row `FORALL` DML failure (`ORA-24381`) | Logs exact failing `product_id` and error reason without aborting valid rows in the batch. |
| `-20201` to `-20232` | `pkg_stockwise_ops` | Empty cart, mismatched arrays, item #2 stockout, missing customer, already-inactive SKU | `"Checkout rolled back: insufficient stock on item #2 (product_id=..., requested=99, available=3)."` |
| `-20099`/`-20199`/`-20299` | All Subprograms (`WHEN OTHERS`) | Unexpected system/database error | Safely rolls back to `SAVEPOINT` and surfaces contextual `SQLERRM` without silently swallowing errors. |

---

### 5. Where should each `COMMIT` happen: inside the procedure or in the program that calls it? Why?

StockWise applies a **two-tier transaction ownership rule**:
1. **Single-action / leaf procedures (`prc_record_sale_item`, `prc_approve_or_fulfill_reorder`, `prc_adjust_product_price`) do NOT issue `COMMIT`.** Instead, each opens a named **`SAVEPOINT`** (`sp_before_sale_item`, `sp_reorder_transition`, `sp_price_adjust`) and executes `ROLLBACK TO <savepoint>` if an error occurs. Why? Because a single POS checkout may call `prc_record_sale_item` five times in a row. If a leaf procedure committed after item #1, then item #2 failing would leave a half-recorded order permanently committed! Leaving `COMMIT` to the caller preserves all-or-nothing atomicity across multi-step workflows.
2. **Top-level orchestrator and batch procedures (`pkg_stockwise_ops.prc_process_order_checkout`, `prc_bulk_generate_reorders`, `prc_deactivate_product`) expose an explicit `p_commit IN NUMBER` control flag** (defaulting to `1` for standalone checkout orchestration and `0` for composable batch/test calls). When `p_commit = 1`, the orchestrator commits once after **every** step succeeds; if any step fails, it executes `ROLLBACK TO sp_checkout_start` before raising the exception, leaving all tables completely untouched (proven directly in `tests/15_test_package_and_transactions.sql`, Test `TC-TX-01`).

---

### 6. What does each window-function result tell you about your business, and what decision could someone make from it?

1. **Top 3 Revenue SKUs per Supplier (`01_product_revenue_ranking.sql` — `ROW_NUMBER`, `RANK`, `DENSE_RANK`):** Identifies each vendor's flagship revenue generators across 390k+ real order lines. *Decision:* Purchasing Officers negotiate tiered bulk discounts and assign higher safety-stock buffers specifically to each supplier's top-3 SKUs.
2. **Month-over-Month Revenue Variance & Growth % (`02_monthly_sales_mom_lag.sql` — `LAG`):** Quantifies exact monthly GBP shifts and percentage acceleration across the annual retail cycle. *Decision:* Regional Managers detect autumn peak ramp-up (September–November) early enough to raise reorder levels before stockouts occur and trim purchasing ahead of January slowdowns.
3. **Cumulative Regional Revenue & 3-Month Rolling Average (`03_country_running_revenue_total.sql` — `SUM() OVER`, `AVG() OVER`):** Tracks year-to-date revenue accumulation alongside a smoothed 3-month trend line for StockWise's top 5 international markets. *Decision:* Finance separates genuine regional growth from one-off wholesale spikes when allocating international logistics budgets.
4. **Wholesale Customer Repurchase Cadence (`04_customer_purchase_intervals_lead.sql` — `LAG`, `LEAD`):** Measures exact days between consecutive orders and compares consecutive order values for top repeat buyers. *Decision:* Account Managers flag VIP accounts whose silence exceeds their historical repurchase interval and trigger proactive retention outreach.
5. **Inventory Valuation Quartiles & Cumulative Share (`05_inventory_value_ntile_abc.sql` — `NTILE(4)`, `SUM() OVER`):** Segments all active SKUs into capital-investment quartiles and computes each SKU's cumulative share of total warehouse valuation. *Decision:* Warehouse Managers enforce frequent cycle counts and stricter reorder monitoring on Quartile-1 (Class A) SKUs representing the majority of tied-up capital.

---

### 7. How will you prove that every object you created compiled without errors?

Run **`tests/12_verify_compilation.sql`** immediately after deploying scripts `00` through `10`:
- **Proof 1 (`USER_OBJECTS`):** Queries `object_name`, `object_type`, `status`, and `last_ddl_time` for all 4 standalone functions, 4 standalone procedures, and the `PKG_STOCKWISE_OPS` specification and body—confirming every row reports `STATUS = 'VALID'`.
- **Proof 2 (`USER_ERRORS`):** Runs `SELECT COUNT(*) AS total_compilation_errors FROM user_errors WHERE name IN (...)`—confirming **`0`** errors across all Phase V objects.
- **Proof 3 (`USER_ARGUMENTS`):** Audits all parameter names and `IN` / `OUT` / `IN OUT` modes across every compiled subprogram.
- Additionally, every DDL script ends with `SHOW ERRORS <OBJECT_TYPE> <OBJECT_NAME>;` so SQL Developer prints `"No errors."` inline during deployment.

---

### 8. What naming convention will you use for procedures, functions, packages, cursors, exceptions, parameters and variables, and why does a convention matter?

| PL/SQL Construct | Prefix / Pattern | StockWise Examples |
| :--- | :--- | :--- |
| **Standalone Procedure** | `prc_<verb>_<noun>` | `prc_record_sale_item`, `prc_bulk_generate_reorders` |
| **Standalone Function** | `fn_<verb>_<noun>` | `fn_calc_reorder_qty`, `fn_validate_stock_availability` |
| **Package** | `pkg_<domain>_<scope>` | `pkg_stockwise_ops` |
| **Private Package Helpers** | `p_<action>` / `f_<action>` | `p_write_audit_entry`, `f_has_pending_reorder` |
| **Explicit Cursor** | `cur_<dataset>` | `cur_low_stock_skus` |
| **User-Defined Exception** | `e_<condition>` | `e_insufficient_stock`, `e_swing_exceeded`, `e_forall_errors` |
| **Parameters** | `p_<meaning>` | `p_product_id`, `p_quantity_adjusted`, `p_status_msg` |
| **Local Variables** | `v_<meaning>` | `v_prod_rec`, `v_new_stock`, `v_running_tot` |
| **Constants** | `c_<meaning>` | `c_status_pending`, `c_action_sale` |
| **Collection Types** | `t_<entity>_tab` | `t_product_id_tab`, `t_quantity_tab` |
| **Savepoints** | `sp_<context>` | `sp_before_sale_item`, `sp_checkout_start` |

**Why this convention matters:**
1. **Prevents silent SQL column-shadowing bugs:** In Oracle PL/SQL, if a parameter or variable shares the exact name of a table column (e.g., `WHERE product_id = product_id`), Oracle resolves both sides to the column name—causing catastrophic full-table updates or deletes. Prefixing parameters with `p_` and variables with `v_` eliminates this class of bug completely.
2. **Instant readability & team maintainability:** Any reviewer or teammate can immediately distinguish an input parameter (`p_`), local state (`v_`), package constant (`c_`), private helper (`p_`/`f_`), or explicit cursor (`cur_`) without scrolling back to the `DECLARE` section.
