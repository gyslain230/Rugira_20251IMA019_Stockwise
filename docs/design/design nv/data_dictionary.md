# StockWise — Phase IV Physical Data Dictionary & Design Justification

**Course:** INSY 8311 — Database Development with PL/SQL  
**Instructor:** Eric Maniraguha  
**Student:** Rugira Gyslain (ID: 20251IMA019)  
**Group:** Group [A/B/C/D — Update Before Submission]  
**Project:** StockWise: Multi-Branch Retail Inventory & Automated Reorder System  
**Phase III Storage:** Data Tablespace = `STOCKWISE_DATA` | Index Tablespace = `STOCKWISE_IDX`

---

## 1. Entity Relationship Diagram (Task 1)

- **Rendered ERD:** `docs/design/erd.png`
- **Editable Source:** `docs/design/stockwise_erd.drawio` (open in [app.diagrams.net](https://app.diagrams.net))
- **Alignment:** Every table, column, Oracle data type, PK, FK, UQ, CK, NN, cardinality, optionality, and delete rule in the ERD matches `01_create_tables.sql` and `02_constraints.sql` 1-to-1.
- **M:N Resolution:** The many-to-many relationship between `ORDERS` and `PRODUCTS` is resolved by the junction table `ORDER_ITEMS` with a surrogate primary key (`order_item_id`) and a composite unique constraint (`uq_order_items_order_prod`) on `(order_id, product_id)`.

---

## 2. Table Definitions & Justifications (Task 2)

### Table 1: `SUPPLIERS`
- **Purpose:** Stores verified wholesale vendors who replenish StockWise retail branches and receive automated purchase requisitions.
- **Normalization (3NF):**
  - **1NF:** Every column holds a single atomic value (`supplier_name`, `contact_email`, `lead_time_days`) with no repeating groups.
  - **2NF:** Single-column surrogate primary key (`supplier_id`), eliminating partial dependencies.
  - **3NF:** All non-key attributes (`supplier_name`, `contact_email`, `lead_time_days`, `is_active`) depend solely on `supplier_id` with no transitive dependencies.
- **Keys:** Surrogate PK `supplier_id` populated via `seq_suppliers_id.NEXTVAL` because vendor names and emails can change during rebranding or corporate mergers; natural uniqueness is still enforced via `uq_suppliers_name`, `uq_suppliers_email`, and case-insensitive `idx_suppliers_upper_email`.

| Column | Oracle Data Type | Nullable | Default | Constraints | Why / Description |
| :--- | :--- | :---: | :--- | :--- | :--- |
| `supplier_id` | `NUMBER(10)` | No | `seq_suppliers_id.NEXTVAL` | `pk_suppliers`, `nn_suppliers_id` | Stable surrogate identifier for vendor records. |
| `supplier_name` | `VARCHAR2(120)` | No | — | `uq_suppliers_name`, `nn_suppliers_name` | Legal vendor trading name; unique to prevent duplicate vendor accounts. |
| `contact_email` | `VARCHAR2(150)` | No | — | `uq_suppliers_email`, `ck_suppliers_email`, `nn_suppliers_email` | Procurement dispatch email; regex-validated and unique across vendors. |
| `lead_time_days` | `NUMBER(3)` | No | `5` | `ck_suppliers_lead_time`, `nn_suppliers_lead_time` | Expected delivery window (1–90 days) used to compute reorder timing. |
| `is_active` | `NUMBER(1)` | No | `1` | `ck_suppliers_is_active`, `nn_suppliers_is_active` | Soft-delete flag (`1`=Active, `0`=Inactive) to retire vendors without losing history. |

---

### Table 2: `CUSTOMERS`
- **Purpose:** Stores registered retail and wholesale buyers extracted from anonymized UCI Online Retail customer IDs.
- **Normalization (3NF):**
  - **1NF:** Atomic customer attributes; modal country resolved during ETL cleaning so each customer has one canonical country.
  - **2NF:** Single-column PK (`customer_id`), no partial dependencies.
  - **3NF:** `customer_name`, `country_name`, and `created_date` depend directly and exclusively on `customer_id`.
- **Keys:** Natural/source anonymized PK `customer_id` preserved directly from UCI Online Retail (`CustomerID`) to maintain exact traceability to the real-world source dataset; `ck_customers_id` enforces `customer_id > 0`.

| Column | Oracle Data Type | Nullable | Default | Constraints | Why / Description |
| :--- | :--- | :---: | :--- | :--- | :--- |
| `customer_id` | `NUMBER(10)` | No | — | `pk_customers`, `ck_customers_id`, `nn_customers_id` | Anonymized positive integer customer identifier from UCI source data. |
| `customer_name` | `VARCHAR2(100)` | No | — | `nn_customers_name` | Display label (`Customer-<ID>`) for reporting and BI dashboards. |
| `country_name` | `VARCHAR2(60)` | No | `'United Kingdom'` | `nn_customers_country` | Standardized customer country (`EIRE` -> `Ireland`, `RSA` -> `South Africa`). |
| `created_date` | `DATE` | No | `SYSDATE` | `nn_customers_created_date` | Date of first recorded transaction (`MIN(invoice_date)`). |

---

### Table 3: `PRODUCTS`
- **Purpose:** Master retail SKU catalog tracking unit pricing, live stock balance, safety stock, reorder thresholds, and primary vendor assignment.
- **Normalization (3NF):**
  - **1NF:** One canonical description per SKU; atomic numeric stock and pricing fields.
  - **2NF:** Single-column surrogate PK (`product_id`), no partial dependencies.
  - **3NF:** Supplier details (`supplier_name`, `contact_email`, `lead_time_days`) are separated into `SUPPLIERS` and referenced only via `supplier_id`, eliminating transitive dependencies.
- **Keys:** Surrogate PK `product_id` (`seq_products_id.NEXTVAL`) insulates child tables (`ORDER_ITEMS`, `REORDER_REQUESTS`, `INVENTORY_AUDIT_LOG`) from SKU reformatting, while `uq_products_stock_code` guarantees unique uppercase `stock_code` values.

| Column | Oracle Data Type | Nullable | Default | Constraints | Why / Description |
| :--- | :--- | :---: | :--- | :--- | :--- |
| `product_id` | `NUMBER(10)` | No | `seq_products_id.NEXTVAL` | `pk_products`, `nn_products_id` | Surrogate primary key for fast integer joins across 500k+ line items. |
| `supplier_id` | `NUMBER(10)` | **Yes** | — | `fk_products_suppliers` (`ON DELETE SET NULL`) | Primary vendor; nullable so catalog items survive vendor removal pending reassignment. |
| `stock_code` | `VARCHAR2(30)` | No | — | `uq_products_stock_code`, `nn_products_stock_code` | Uppercase retail SKU identifier from UCI dataset. |
| `description` | `VARCHAR2(200)` | No | — | `nn_products_description` | Canonical cleaned product name displayed at POS and on invoices. |
| `unit_price` | `NUMBER(10,2)` | No | — | `ck_products_unit_price` (`> 0`), `nn_products_unit_price` | Active retail price in GBP; strictly positive to block bad-debt/zero entries. |
| `current_stock_level` | `NUMBER(10)` | No | `0` | `ck_products_stock_level` (`>= 0`), `nn_products_stock_level` | Live stock on hand; non-negative check prevents overselling. |
| `reorder_level` | `NUMBER(10)` | No | `20` | `ck_products_reorder_level`, `ck_products_reorder_safety`, `nn_products_reorder_level` | Threshold triggering automated replenishment; enforced `>= safety_stock`. |
| `safety_stock` | `NUMBER(10)` | No | `10` | `ck_products_safety_stock` (`>= 0`), `nn_products_safety_stock` | Minimum emergency buffer stock before CRITICAL alert triggers. |
| `is_active` | `NUMBER(1)` | No | `1` | `ck_products_is_active` (`IN (0,1)`), `nn_products_is_active` | Soft-delete flag preserving sales history for discontinued SKUs. |

---

### Table 4: `ORDERS`
- **Purpose:** Records point-of-sale and wholesale invoice headers, order timestamps, statuses, and reconciled financial totals.
- **Normalization (3NF):**
  - **1NF:** Atomic header attributes; individual purchased products are normalized into `ORDER_ITEMS`.
  - **2NF:** Single-column surrogate PK (`order_id`).
  - **3NF:** Customer attributes (`customer_name`, `country_name`) live in `CUSTOMERS` and are referenced solely via `customer_id`.
- **Keys:** Surrogate PK `order_id` (`seq_orders_id.NEXTVAL`) paired with `uq_orders_invoice_number` on the business invoice code (including `'C'`-prefixed cancellation invoices).

| Column | Oracle Data Type | Nullable | Default | Constraints | Why / Description |
| :--- | :--- | :---: | :--- | :--- | :--- |
| `order_id` | `NUMBER(10)` | No | `seq_orders_id.NEXTVAL` | `pk_orders`, `nn_orders_id` | Surrogate primary key for order headers. |
| `customer_id` | `NUMBER(10)` | **Yes** | — | `fk_orders_customers` (`NO ACTION`) | Registered buyer reference; `NULL` permits unregistered walk-in guest POS sales. |
| `invoice_number` | `VARCHAR2(20)` | No | — | `uq_orders_invoice_number`, `nn_orders_invoice_no` | Unique business receipt/invoice code from POS (`C%` denotes cancellation). |
| `order_date` | `TIMESTAMP` | No | `SYSTIMESTAMP` | `nn_orders_order_date` | Exact date and time of transaction for chronological BI trends. |
| `total_amount` | `NUMBER(12,2)` | No | `0` | `ck_orders_amount_status`, `nn_orders_total_amount` | Reconciled invoice total; cross-checked against `order_status` (`>=0` for active, `<=0` for cancelled). |
| `order_status` | `VARCHAR2(15)` | No | `'COMPLETED'` | `ck_orders_status`, `nn_orders_status` | Lifecycle state restricted to `PENDING`, `COMPLETED`, or `CANCELLED`. |

---

### Table 5: `ORDER_ITEMS` (Junction Table)
- **Purpose:** Resolves the M:N relationship between `ORDERS` and `PRODUCTS`, storing each SKU line quantity, historical sale price, and exact line subtotal.
- **Normalization (3NF):**
  - **1NF:** One distinct SKU line per row (same-invoice duplicate SKU scans aggregated during `06_clean.sql`).
  - **2NF:** Single-column surrogate PK (`order_item_id`) plus composite unique key `(order_id, product_id)`; all attributes depend on the full line item.
  - **3NF:** `unit_price` is intentionally captured at transaction time (not a transitive dependency on `PRODUCTS.unit_price`, which changes over time) to preserve historical invoice accuracy. `subtotal` is constrained via `ck_order_items_subtotal` (`subtotal = ROUND(quantity * unit_price, 2)`) for rapid reporting while guaranteeing zero arithmetic drift.
- **Keys:** Surrogate PK `order_item_id` (`seq_order_items_id.NEXTVAL`) + composite unique key `uq_order_items_order_prod (order_id, product_id)`.

| Column | Oracle Data Type | Nullable | Default | Constraints | Why / Description |
| :--- | :--- | :---: | :--- | :--- | :--- |
| `order_item_id` | `NUMBER(12)` | No | `seq_order_items_id.NEXTVAL` | `pk_order_items`, `nn_order_items_id` | Surrogate primary key sized for millions of retail line items. |
| `order_id` | `NUMBER(10)` | No | — | `fk_order_items_orders` (`ON DELETE CASCADE`), `uq_order_items_order_prod`, `nn_order_items_order_id` | Parent invoice header reference. |
| `product_id` | `NUMBER(10)` | No | — | `fk_order_items_products` (`NO ACTION`), `uq_order_items_order_prod`, `nn_order_items_product_id` | Purchased product reference. |
| `quantity` | `NUMBER(10)` | No | — | `ck_order_items_quantity` (`<> 0`), `nn_order_items_quantity` | Units sold (positive) or returned on cancelled invoices (negative); zero disallowed. |
| `unit_price` | `NUMBER(10,2)` | No | — | `ck_order_items_unit_price` (`> 0`), `nn_order_items_unit_price` | Historical unit price frozen at point of sale. |
| `subtotal` | `NUMBER(12,2)` | No | — | `ck_order_items_subtotal`, `nn_order_items_subtotal` | Verified line total strictly equal to `ROUND(quantity * unit_price, 2)`. |

---

### Table 6: `REORDER_REQUESTS`
- **Purpose:** Tracks automated and manual purchase requisitions generated when a product's stock falls at or below its `reorder_level`.
- **Normalization (3NF):**
  - **1NF/2NF/3NF:** Single-column PK (`reorder_id`); every non-key column (`quantity_requested`, `request_date`, `approved_date`, `status`) describes the requisition event itself. Storing `supplier_id` directly on the requisition (rather than deriving it from `PRODUCTS.supplier_id`) is required for historical accuracy because a product's assigned supplier may change after a requisition is raised.
- **Keys:** Surrogate PK `reorder_id` (`seq_reorder_requests_id.NEXTVAL`).

| Column | Oracle Data Type | Nullable | Default | Constraints | Why / Description |
| :--- | :--- | :---: | :--- | :--- | :--- |
| `reorder_id` | `NUMBER(10)` | No | `seq_reorder_requests_id.NEXTVAL` | `pk_reorder_requests`, `nn_reorder_id` | Unique requisition identifier. |
| `product_id` | `NUMBER(10)` | No | — | `fk_reorder_products` (`NO ACTION`), `nn_reorder_product_id` | SKU being replenished. |
| `supplier_id` | `NUMBER(10)` | No | — | `fk_reorder_suppliers` (`NO ACTION`), `nn_reorder_supplier_id` | Fulfilling vendor locked at requisition time. |
| `quantity_requested` | `NUMBER(10)` | No | — | `ck_reorder_qty_requested` (`> 0`), `nn_reorder_qty_req` | Units ordered; strictly positive. |
| `request_date` | `TIMESTAMP` | No | `SYSTIMESTAMP` | `nn_reorder_req_date` | Timestamp when low-stock alert raised the request. |
| `approved_date` | `TIMESTAMP` | **Yes** | — | `ck_reorder_approved_date`, `ck_reorder_approval_state` | Timestamp of Purchasing Officer sign-off; must be `>= request_date` when set. |
| `status` | `VARCHAR2(15)` | No | `'PENDING'` | `ck_reorder_status`, `ck_reorder_approval_state`, `nn_reorder_status` | Workflow state (`PENDING`, `APPROVED`, `FULFILLED`, `CANCELLED`), synchronized with `approved_date`. |

---

### Table 7: `INVENTORY_AUDIT_LOG`
- **Purpose:** Immutable compliance log capturing every stock deduction, restock receipt, price update, and manual adjustment for internal auditing.
- **Normalization (3NF):**
  - **1NF/2NF/3NF:** Atomic before/after audit snapshots keyed by surrogate PK `audit_id`; product metadata stays in `PRODUCTS`.
- **Keys:** Surrogate PK `audit_id` (`seq_inv_audit_id.NEXTVAL`).

| Column | Oracle Data Type | Nullable | Default | Constraints | Why / Description |
| :--- | :--- | :---: | :--- | :--- | :--- |
| `audit_id` | `NUMBER(12)` | No | `seq_inv_audit_id.NEXTVAL` | `pk_inventory_audit_log`, `nn_inv_audit_id` | Monotonic unique audit event ID. |
| `product_id` | `NUMBER(10)` | No | — | `fk_inv_audit_products` (`NO ACTION`), `nn_inv_audit_product_id` | Audited product reference. |
| `action_type` | `VARCHAR2(30)` | No | — | `ck_inv_audit_action_type`, `nn_inv_audit_action_type` | Event category (`SALE_DEDUCTION`, `RESTOCK_RECEIPT`, `PRICE_UPDATE`, `MANUAL_ADJUSTMENT`, `INITIAL_LOAD`). |
| `old_stock_level` | `NUMBER(10)` | **Yes** | — | `ck_inv_audit_old_stock` (`>= 0`) | Stock balance prior to event (null if price-only change). |
| `new_stock_level` | `NUMBER(10)` | **Yes** | — | `ck_inv_audit_new_stock` (`>= 0`) | Stock balance after event. |
| `old_unit_price` | `NUMBER(10,2)` | **Yes** | — | `ck_inv_audit_old_price` (`>= 0`) | Price prior to change (null if stock-only event). |
| `new_unit_price` | `NUMBER(10,2)` | **Yes** | — | `ck_inv_audit_new_price` (`>= 0`) | Price after change. |
| `changed_by` | `VARCHAR2(60)` | No | `USER` | `nn_inv_audit_changed_by` | Oracle database account or application user responsible. |
| `changed_at` | `TIMESTAMP` | No | `SYSTIMESTAMP` | `nn_inv_audit_changed_at` | Exact audit event timestamp. |

---

## 3. Referential Integrity & Delete Rules (Task 4)

### 3.1 Oracle Referential Actions Reference (In Own Words)

| Action | Supported in Oracle? | What happens when the parent row changes or is deleted | When to use it |
| :--- | :---: | :--- | :--- |
| `NO ACTION` (default) | **Yes** | Oracle checks child tables at the end of the statement (or commit if deferred) and raises `ORA-02292` if any child row still references the parent key, aborting the delete or key update. | Use whenever child records represent financial, legal, or audit history (e.g., invoices, sales lines, audit logs) that must never be silently erased; pair with soft-delete flags (`is_active = 0`). |
| `ON DELETE CASCADE` | **Yes** | When a parent row is deleted, Oracle automatically deletes every matching child row in the dependent table within the same transaction. | Use strictly for tightly coupled weak/dependent entities (such as `ORDER_ITEMS` belonging to an `ORDER`) that have no standalone business meaning once the parent header is removed. |
| `ON DELETE SET NULL` | **Yes** | When a parent row is deleted, Oracle keeps all child rows intact and sets their foreign-key column to `NULL` (requires the FK column to be nullable). | Use when child entities remain valuable even after an optional parent leaves—for instance, keeping `PRODUCTS` in the catalog when a `SUPPLIER` is removed until reassigned. |
| `ON DELETE SET DEFAULT` | **No** | Not natively supported in Oracle SQL DDL (attempting it throws a syntax error). Would otherwise reset the child FK to a column default value. | In Oracle, emulate only if strictly required via an explicit `BEFORE DELETE` trigger or PL/SQL API procedure that reassigns children to a placeholder parent before deletion. |
| `ON UPDATE CASCADE` | **No** | Not supported in Oracle SQL DDL; updating a parent PK that has referencing children raises `ORA-02292` unless handled manually. | Avoid mutable primary keys altogether by using immutable surrogate keys (sequences); if a natural key update is unavoidable, handle it in a controlled PL/SQL procedure or deferrable constraint transaction. |

### 3.2 StockWise Foreign-Key Decision Table (All 7 Relationships)

| Foreign Key Name | Child Table | Parent Table | Delete Rule Chosen | Why |
| :--- | :--- | :--- | :--- | :--- |
| `fk_products_suppliers` | `PRODUCTS` | `SUPPLIERS` | `ON DELETE SET NULL` | Products remain on record for historical reporting and stock audits if a supplier leaves, with `supplier_id` set to `NULL` until reassigned. |
| `fk_orders_customers` | `ORDERS` | `CUSTOMERS` | `NO ACTION` | Registered customers linked to completed invoices must not be deleted accidentally; financial and tax audit trails require preserving customer-order links. |
| `fk_order_items_orders` | `ORDER_ITEMS` | `ORDERS` | `ON DELETE CASCADE` | Line items are dependent child records with no independent business meaning without their parent order header; deleting a draft/test order cleanly removes its line items. |
| `fk_order_items_products` | `ORDER_ITEMS` | `PRODUCTS` | `NO ACTION` | A product that has ever been sold must never be physically deleted (it is soft-deleted via `is_active = 0` instead), safeguarding historical revenue totals. |
| `fk_reorder_products` | `REORDER_REQUESTS` | `PRODUCTS` | `NO ACTION` | Blocks physical deletion of products that have procurement history, preserving an unbroken purchasing audit trail. |
| `fk_reorder_suppliers` | `REORDER_REQUESTS` | `SUPPLIERS` | `NO ACTION` | Prevents removing a vendor while purchase requisitions reference them; retired vendors should be deactivated via `is_active = 0`. |
| `fk_inv_audit_products` | `INVENTORY_AUDIT_LOG` | `PRODUCTS` | `NO ACTION` | `INVENTORY_AUDIT_LOG` is an append-only compliance record; blocking parent deletion guarantees permanent inventory traceability. |

### 3.3 Handling Parent Key Updates in Oracle Without `ON UPDATE CASCADE`

Because Oracle does not support `ON UPDATE CASCADE`, StockWise prevents parent-key update anomalies primarily through **immutable surrogate primary keys** (`supplier_id`, `product_id`, `order_id`, `order_item_id`, `reorder_id`, `audit_id` populated via sequences), meaning business attributes like `stock_code`, `supplier_name`, or `invoice_number` can be updated freely without ever touching a foreign key. For `CUSTOMERS` (which uses a natural anonymized `customer_id`), if a key merge or renumbering were ever required, the safe Oracle pattern is to declare the FK `DEFERRABLE INITIALLY DEFERRED` or execute a controlled PL/SQL transaction that inserts the new parent row, updates child `ORDERS.customer_id` references to the new key, and deletes the old parent row atomically before committing.

---

## 4. Index Strategy & Justifications (Task 5)

All non-PK/UQ indexes and PK/UQ backing indexes are stored in the Phase III Index Tablespace (`STOCKWISE_IDX`).

| Index Name | Table | Columns / Expression | Type | Justification |
| :--- | :--- | :--- | :--- | :--- |
| `idx_products_supplier_id` | `PRODUCTS` | `(supplier_id)` | B-Tree (FK) | Prevents child table locks on `SUPPLIERS` deletes (`ON DELETE SET NULL`) and accelerates supplier-catalog joins. |
| `idx_orders_customer_id` | `ORDERS` | `(customer_id)` | B-Tree (FK) | Prevents locking on `CUSTOMERS` deletes (`NO ACTION`) and speeds up customer order history lookups. |
| `idx_order_items_order_id` | `ORDER_ITEMS` | `(order_id)` | B-Tree (FK) | Essential for fast `ON DELETE CASCADE` lookups and invoice line-item retrieval across 500k+ rows. |
| `idx_order_items_product_id` | `ORDER_ITEMS` | `(product_id)` | B-Tree (FK) | Accelerates product sales velocity aggregations and `NO ACTION` parent delete verification. |
| `idx_reorder_product_id` | `REORDER_REQUESTS` | `(product_id)` | B-Tree (FK) | Speeds up duplicate pending-reorder checks (`EXISTS`) during automated low-stock alerts. |
| `idx_reorder_supplier_id` | `REORDER_REQUESTS` | `(supplier_id)` | B-Tree (FK) | Speeds up vendor fulfillment queues and `NO ACTION` parent delete checks. |
| `idx_inv_audit_product_id` | `INVENTORY_AUDIT_LOG` | `(product_id)` | B-Tree (FK) | Accelerates per-product compliance history queries and prevents locking on `PRODUCTS`. |
| `idx_orders_status_date` | `ORDERS` | `(order_status, order_date)` | **Composite** | Directly serves `WHERE order_status = 'COMPLETED' AND order_date >= ... ORDER BY order_date`, eliminating full table scans (verified via `EXPLAIN PLAN`). |
| `idx_products_active_stock` | `PRODUCTS` | `(is_active, current_stock_level, reorder_level)` | **Composite** | Allows index-only/range scanning for active low-stock alert sweeps (`is_active = 1 AND current_stock_level <= reorder_level`). |
| `idx_reorder_status_date` | `REORDER_REQUESTS` | `(status, request_date)` | **Composite** | Accelerates the Purchasing Officer's `PENDING` queue ordered chronologically. |
| `idx_suppliers_upper_email` | `SUPPLIERS` | `(UPPER(contact_email))` | **Unique Function-Based** | Enforces case-insensitive email uniqueness so `Orders@x.co.uk` and `orders@x.co.uk` cannot coexist. |
| `idx_customers_upper_country` | `CUSTOMERS` | `(UPPER(country_name))` | **Function-Based** | Enables index range scans on case-insensitive country filters (`WHERE UPPER(country_name) = 'GERMANY'`). |
| `idx_products_upper_desc` | `PRODUCTS` | `(UPPER(description))` | **Function-Based** | Speeds up case-insensitive POS item searches by product description prefix. |

---

## 5. Views & Business Justifications (Task 6)

| View Name | Category | Protection / Clause | Purpose & Business Users |
| :--- | :--- | :--- | :--- |
| `vw_order_fulfillment_report` | Reporting View (5-table JOIN) | Standard | Denormalizes `ORDERS`, `ORDER_ITEMS`, `PRODUCTS`, `CUSTOMERS` (LEFT JOIN), and `SUPPLIERS` (LEFT JOIN) into a clean fulfillment report for Store Managers and Finance Auditors. |
| `vw_monthly_country_sales` | Summary View (`GROUP BY`) | Standard | Pre-aggregates monthly completed order counts, units sold, gross revenue, and average order value per country for Power BI executive dashboards. |
| `vw_product_reorder_summary` | Summary View (`GROUP BY`) | Standard | Combines lifetime sales volume with current stock, safety stock, and reorder levels to flag every active SKU as `CRITICAL`, `LOW_STOCK`, or `HEALTHY`. |
| `vw_active_catalog_readonly` | Protected View | `WITH READ ONLY` | Exposes active SKU pricing and lead times to POS terminals and read-only BI analysts while guaranteeing Oracle blocks any DML (`ORA-42399`). |
| `vw_pending_reorders_check` | Protected View | `WITH CHECK OPTION` | Scopes Purchasing Clerks to `status = 'PENDING'` requisitions and prevents unauthorized status transitions out of the pending queue without using the formal approval procedure. |
