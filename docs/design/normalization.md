# Step-by-Step Database Normalization ($UNF \rightarrow 1NF \rightarrow 2NF \rightarrow 3NF$)

**Project:** StockWise: Multi-Branch Retail Inventory & Automated Reorder System  
**Course:** INSY 8311 — Database Development with PL/SQL  
**Instructor:** Eric Maniraguha  
**Student:** Rugira Gyslain (ID: 20251IMA019)  
**Source Dataset:** `data/raw/Online Retail.xlsx` (UCI Online Retail Dataset)

---

## 1. Entity Identification Summary

Inspecting the raw transactional dataset alongside the operational requirements of StockWise (Phase I BPMN workflow) reveals **7 normalized relational entities** (exceeding the minimum target of 5 tables):

1. **`CUSTOMERS`** — Stores unique customer accounts and geographic locations (`Customer_ID` PK), eliminating repeated customer and country metadata across invoices.
2. **`SUPPLIERS`** — Stores external procurement vendors and replenishment lead times (`Supplier_ID` PK), eliminating vendor attributes from product rows.
3. **`PRODUCTS`** — Master merchandise catalog (`Product_ID` PK, `Supplier_ID` FK), holding unique SKU codes (`Stock_Code`), standardized descriptions, unit catalog prices, live stock levels, safety stock, and reorder thresholds.
4. **`ORDERS`** — Sales transaction header table (`Order_ID` PK, `Customer_ID` FK), recording each unique invoice (`Invoice_Number`), transaction timestamp (`Order_Date`), order total, and status.
5. **`ORDER_ITEMS`** — **Associative junction table** (`OrderItem_ID` PK, `Order_ID` FK, `Product_ID` FK) resolving the **Many-to-Many ($M:N$)** relationship between `ORDERS` and `PRODUCTS` (one order contains many products, and one product appears in many orders).
6. **`REORDER_REQUESTS`** — Operational replenishment queue (`Reorder_ID` PK, `Product_ID` FK, `Supplier_ID` FK) generated automatically by PL/SQL triggers when `Current_Stock_Level <= Reorder_Level`.
7. **`INVENTORY_AUDIT_LOG`** — Append-only compliance ledger (`Audit_ID` PK, `Product_ID` FK) recording all stock deductions, restocks, and price changes.

---

## 2. Real Data Sample Selected for Normalization Walkthrough

To trace every normalization step transparently, five real transactional records are extracted directly from `data/raw/Online Retail.xlsx` (rows 1, 2, 8, 10, and 50 of the spreadsheet, spanning three invoices `536365`, `536366`, and `536373`, two customers `17850` and `13047`, and a repeated product `85123A`):

| Raw Row # | InvoiceNo | StockCode | Description | Quantity | InvoiceDate | UnitPrice | CustomerID | Country |
|---|---|---|---|---|---|---|---|---|
| Row 1 | `536365` | `85123A` | `WHITE HANGING HEART T-LIGHT HOLDER` | `6` | `2010-12-01 08:26:00` | `2.55` | `17850` | `United Kingdom` |
| Row 2 | `536365` | `71053` | `WHITE METAL LANTERN` | `6` | `2010-12-01 08:26:00` | `3.39` | `17850` | `United Kingdom` |
| Row 8 | `536366` | `22633` | `HAND WARMER UNION JACK` | `6` | `2010-12-01 08:28:00` | `1.85` | `17850` | `United Kingdom` |
| Row 10 | `536367` | `84879` | `ASSORTED COLOUR BIRD ORNAMENT` | `32` | `2010-12-01 08:34:00` | `1.69` | `13047` | `United Kingdom` |
| Row 50 | `536373` | `85123A` | `WHITE HANGING HEART T-LIGHT HOLDER` | `6` | `2010-12-01 09:02:00` | `2.55` | `17850` | `United Kingdom` |

---

## 3. Step-by-Step Normalization ($UNF \rightarrow 1NF \rightarrow 2NF \rightarrow 3NF$)

### Stage 0: Unnormalized Form (UNF)
When grouped by business transaction (`InvoiceNo`), a single sales invoice holds a **repeating group** of purchased line items `(StockCode, Description, Quantity, UnitPrice)` nested inside the invoice header, violating atomicity.

**UNF Representation (`RAW_INVOICE_UNF`):**
* **Key:** `InvoiceNo`

| InvoiceNo | InvoiceDate | CustomerID | Country | Line_Items (Repeating Group: `{StockCode, Description, Quantity, UnitPrice}`) |
|---|---|---|---|---|
| `536365` | `2010-12-01 08:26:00` | `17850` | `United Kingdom` | `{85123A, WHITE HANGING HEART T-LIGHT HOLDER, 6, 2.55}, {71053, WHITE METAL LANTERN, 6, 3.39}` |
| `536366` | `2010-12-01 08:28:00` | `17850` | `United Kingdom` | `{22633, HAND WARMER UNION JACK, 6, 1.85}` |
| `536367` | `2010-12-01 08:34:00` | `13047` | `United Kingdom` | `{84879, ASSORTED COLOUR BIRD ORNAMENT, 32, 1.69}` |
| `536373` | `2010-12-01 09:02:00` | `17850` | `United Kingdom` | `{85123A, WHITE HANGING HEART T-LIGHT HOLDER, 6, 2.55}` |

---

### Stage 1: First Normal Form (1NF)
* **Dependency Removed (1 sentence):** We eliminated the multi-valued **repeating group** of purchased items within each invoice by flattening every line item into an atomic single-valued row uniquely identified by the composite key `(InvoiceNo, StockCode)`.

**1NF Table (`INVOICE_LINE_1NF`):**
* **Primary Key:** `(InvoiceNo, StockCode)`

| InvoiceNo (PK) | StockCode (PK) | Description | Quantity | InvoiceDate | UnitPrice | CustomerID | Country |
|---|---|---|---|---|---|---|---|
| `536365` | `85123A` | `WHITE HANGING HEART T-LIGHT HOLDER` | `6` | `2010-12-01 08:26:00` | `2.55` | `17850` | `United Kingdom` |
| `536365` | `71053` | `WHITE METAL LANTERN` | `6` | `2010-12-01 08:26:00` | `3.39` | `17850` | `United Kingdom` |
| `536366` | `22633` | `HAND WARMER UNION JACK` | `6` | `2010-12-01 08:28:00` | `1.85` | `17850` | `United Kingdom` |
| `536367` | `84879` | `ASSORTED COLOUR BIRD ORNAMENT` | `32` | `2010-12-01 08:34:00` | `1.69` | `13047` | `United Kingdom` |
| `536373` | `85123A` | `WHITE HANGING HEART T-LIGHT HOLDER` | `6` | `2010-12-01 09:02:00` | `2.55` | `17850` | `United Kingdom` |

---

### Stage 2: Second Normal Form (2NF)
* **Dependencies Removed (1 sentence each):**
  1. **Order Header Split (`ORDERS_2NF`):** We removed the **partial dependency** of `InvoiceDate`, `CustomerID`, and `Country` on `InvoiceNo` alone (part of the composite key) by moving order-level attributes into `ORDERS_2NF`.
  2. **Product Catalog Split (`PRODUCTS_2NF`):** We removed the **partial dependency** of `Description` and standard catalog `Unit_Price` on `StockCode` alone by moving merchandise attributes into `PRODUCTS_2NF`, leaving line-item `Quantity` and historical transaction `Unit_Price` in `ORDER_ITEMS_2NF`.

**2NF Table A — `ORDERS_2NF` (PK: `InvoiceNo`):**

| InvoiceNo (PK) | InvoiceDate | CustomerID | Country |
|---|---|---|---|
| `536365` | `2010-12-01 08:26:00` | `17850` | `United Kingdom` |
| `536366` | `2010-12-01 08:28:00` | `17850` | `United Kingdom` |
| `536367` | `2010-12-01 08:34:00` | `13047` | `United Kingdom` |
| `536373` | `2010-12-01 09:02:00` | `17850` | `United Kingdom` |

**2NF Table B — `PRODUCTS_2NF` (PK: `StockCode`):**

| StockCode (PK) | Description | Catalog_Unit_Price |
|---|---|---|
| `85123A` | `WHITE HANGING HEART T-LIGHT HOLDER` | `2.55` |
| `71053` | `WHITE METAL LANTERN` | `3.39` |
| `22633` | `HAND WARMER UNION JACK` | `1.85` |
| `84879` | `ASSORTED COLOUR BIRD ORNAMENT` | `1.69` |

**2NF Table C — `ORDER_ITEMS_2NF` (PK: `(InvoiceNo, StockCode)`):**

| InvoiceNo (PK, FK) | StockCode (PK, FK) | Quantity | Transaction_Unit_Price | Subtotal |
|---|---|---|---|---|
| `536365` | `85123A` | `6` | `2.55` | `15.30` |
| `536365` | `71053` | `6` | `3.39` | `20.34` |
| `536366` | `22633` | `6` | `1.85` | `11.10` |
| `536367` | `84879` | `32` | `1.69` | `54.08` |
| `536373` | `85123A` | `6` | `2.55` | `15.30` |

---

### Stage 3: Third Normal Form (3NF)
* **Dependencies Removed (1 sentence each):**
  1. **Customer Dimension Split (`CUSTOMERS`):** We removed the **transitive dependency** `InvoiceNo -> CustomerID -> Country` by extracting `Country_Name` into a dedicated `CUSTOMERS` table keyed by `Customer_ID`.
  2. **Supplier Dimension Split (`SUPPLIERS`):** We removed the **transitive dependency** `Product_ID -> Supplier_ID -> {Supplier_Name, Contact_Email, Lead_Time_Days}` by isolating vendor procurement attributes into `SUPPLIERS` and adding surrogate primary keys (`Order_ID`, `Product_ID`, `OrderItem_ID`) plus StockWise operational tables (`REORDER_REQUESTS`, `INVENTORY_AUDIT_LOG`).

**3NF Table 1 — `CUSTOMERS` (PK: `Customer_ID`):**

| Customer_ID (PK) | Customer_Name | Country_Name | Created_Date |
|---|---|---|---|
| `17850` | `Customer-17850` | `United Kingdom` | `2010-12-01` |
| `13047` | `Customer-13047` | `United Kingdom` | `2010-12-01` |

**3NF Table 2 — `SUPPLIERS` (PK: `Supplier_ID`):**

| Supplier_ID (PK) | Supplier_Name | Contact_Email | Lead_Time_Days | Is_Active |
|---|---|---|---|---|
| `101` | `UK Home & Gift Wholesale Ltd` | `orders@ukhomegift.co.uk` | `5` | `1` |
| `102` | `Britannia Seasonal Crafts PLC` | `supply@britanniacrafts.co.uk` | `7` | `1` |

**3NF Table 3 — `PRODUCTS` (PK: `Product_ID`, FK: `Supplier_ID`):**

| Product_ID (PK) | Supplier_ID (FK) | Stock_Code (UQ) | Description | Unit_Price | Current_Stock_Level | Reorder_Level | Safety_Stock | Is_Active |
|---|---|---|---|---|---|---|---|---|
| `1001` | `101` | `85123A` | `WHITE HANGING HEART T-LIGHT HOLDER` | `2.55` | `120` | `30` | `12` | `1` |
| `1002` | `101` | `71053` | `WHITE METAL LANTERN` | `3.39` | `85` | `25` | `10` | `1` |
| `1003` | `102` | `22633` | `HAND WARMER UNION JACK` | `1.85` | `150` | `35` | `15` | `1` |
| `1004` | `101` | `84879` | `ASSORTED COLOUR BIRD ORNAMENT` | `1.69` | `200` | `45` | `18` | `1` |

**3NF Table 4 — `ORDERS` (PK: `Order_ID`, FK: `Customer_ID`):**

| Order_ID (PK) | Customer_ID (FK) | Invoice_Number (UQ) | Order_Date | Total_Amount | Order_Status |
|---|---|---|---|---|---|
| `5001` | `17850` | `536365` | `2010-12-01 08:26:00` | `139.12` | `COMPLETED` |
| `5002` | `17850` | `536366` | `2010-12-01 08:28:00` | `22.20` | `COMPLETED` |
| `5003` | `13047` | `536367` | `2010-12-01 08:34:00` | `278.73` | `COMPLETED` |
| `5004` | `17850` | `536373` | `2010-12-01 09:02:00` | `259.86` | `COMPLETED` |

**3NF Table 5 — `ORDER_ITEMS` (PK: `OrderItem_ID`, FKs: `Order_ID`, `Product_ID`):**

| OrderItem_ID (PK) | Order_ID (FK) | Product_ID (FK) | Quantity | Unit_Price | Subtotal |
|---|---|---|---|---|---|
| `90001` | `5001` | `1001` | `6` | `2.55` | `15.30` |
| `90002` | `5001` | `1002` | `6` | `3.39` | `20.34` |
| `90008` | `5002` | `1003` | `6` | `1.85` | `11.10` |
| `90010` | `5003` | `1004` | `32` | `1.69` | `54.08` |
| `90050` | `5004` | `1001` | `6` | `2.55` | `15.30` |

**3NF Table 6 — `REORDER_REQUESTS` (PK: `Reorder_ID`, FKs: `Product_ID`, `Supplier_ID`) — *Operational Table*:**

| Reorder_ID (PK) | Product_ID (FK) | Supplier_ID (FK) | Quantity_Requested | Request_Date | Approved_Date | Status |
|---|---|---|---|---|---|---|
| `7001` | `1001` | `101` | `150` | `2010-12-02 14:15:00` | `2010-12-02 16:00:00` | `APPROVED` |

**3NF Table 7 — `INVENTORY_AUDIT_LOG` (PK: `Audit_ID`, FK: `Product_ID`) — *Audit Ledger*:**

| Audit_ID (PK) | Product_ID (FK) | Action_Type | Old_Stock_Level | New_Stock_Level | Old_Unit_Price | New_Unit_Price | Changed_By | Changed_At |
|---|---|---|---|---|---|---|---|---|
| `80001` | `1001` | `SALE_DEDUCTION` | `126` | `120` | `2.55` | `2.55` | `STOCKWISE_POS` | `2010-12-01 08:26:00` |

---

## 4. Raw-to-3NF Field Mapping & Phase IV Cleaning Checklist

Every column in `data/raw/Online Retail.xlsx` is mapped below to its target 3NF table and column, along with required type conversions and ETL cleaning transformations for Phase IV:

| Raw Column | Target 3NF Table | Target 3NF Column | Kept / Derived / Dropped | Required Type Conversion | Phase IV Cleaning & Transformation Rule |
|---|---|---|---|---|---|
| `InvoiceNo` | `ORDERS` | `Invoice_Number` | **Kept** (plus generates surrogate `Order_ID`) | Text (`object`) $\rightarrow$ Clean Alphanumeric String | Trim whitespace; separate `C`-prefixed rows into `Order_Status = 'CANCELLED'`; quarantine `A`-prefixed bad-debt rows (`3` rows). |
| `StockCode` | `PRODUCTS` | `Stock_Code` | **Kept** (plus generates surrogate `Product_ID`) | Text (`object`) $\rightarrow$ Uppercase Alphanumeric SKU | Trim whitespace and convert to `UPPER()` to merge `112` case variants (`85123a` $\rightarrow$ `85123A`); filter out `2,995` non-merchandise service codes (`POST`, `DOT`, `M`, `BANK CHARGES`, etc.). |
| `Description` | `PRODUCTS` | `Description` | **Kept** | Text (`object`) $\rightarrow$ Standardized Title String | Strip leading/trailing spaces (`113,452` rows); resolve `647` multi-description SKUs by selecting the canonical uppercase description; drop `1,454` null-description adjustment rows. |
| `Quantity` | `ORDER_ITEMS` | `Quantity` | **Kept** (also aggregates into `PRODUCTS.Current_Stock_Level` & `ORDER_ITEMS.Subtotal`) | Signed Integer (`int64`) $\rightarrow$ Positive Integer (`> 0` for sales) | Remove `5,268` exact duplicate rows; separate negative quantities (`10,624` rows) into cancellation/return adjustments; verify extreme bulk outliers (`|Qty| >= 10,000`). |
| `InvoiceDate` | `ORDERS` | `Order_Date` | **Kept** (earliest invoice per customer also populates `CUSTOMERS.Created_Date`) | Excel Datetime $\rightarrow$ Date/Timestamp | Validate chronological bounds (`2010-12-01` to `2011-12-09`); enforce non-null constraint. |
| `UnitPrice` | `ORDER_ITEMS` & `PRODUCTS` | `ORDER_ITEMS.Unit_Price` & `PRODUCTS.Unit_Price` | **Kept** (historical transaction price in `ORDER_ITEMS`; latest canonical price in `PRODUCTS`) | Floating-point (`float64`) $\rightarrow$ Fixed-point Currency (`2` decimal places) | Round `4` fractional sub-penny prices to 2 decimals; quarantine `2` negative bad-debt prices; flag `2,515` zero-price rows as promotional/internal transfers. |
| `CustomerID` | `CUSTOMERS` & `ORDERS` | `CUSTOMERS.Customer_ID` & `ORDERS.Customer_ID` | **Kept** (also derives anonymised `Customer_Name = 'Customer-' || Customer_ID`) | Floating-point (`float64` with `NaN`) $\rightarrow$ Integer ID (Nullable FK on `ORDERS`) | Cast non-null floats (e.g., `17850.0`) to whole integers (`17850`); retain `135,080` null `CustomerID` rows as `NULL` FK in `ORDERS` to preserve guest POS sales without fabricating customer IDs. |
| `Country` | `CUSTOMERS` | `Country_Name` | **Kept** | Text (`object`) $\rightarrow$ Standardized Country Name | Normalize `EIRE` (`8,196` rows) $\rightarrow$ `Ireland` and `RSA` (`58` rows) $\rightarrow$ `South Africa`; resolve `8` multi-country customers using their modal (most frequent) country; standardize `Unspecified` (`446` rows). |
| *(Derived)* | `SUPPLIERS` | `Supplier_ID`, `Supplier_Name`, `Contact_Email`, `Lead_Time_Days`, `Is_Active` | **Derived (Domain Enrichment)** | Generated Master Data | Assign merchandise categories/SKUs to verified wholesale suppliers with realistic lead times (`3–14` days) to support automated EOQ replenishment. |
| *(Derived)* | `PRODUCTS` | `Current_Stock_Level`, `Reorder_Level`, `Safety_Stock`, `Is_Active` | **Derived (Inventory Control)** | Computed Numeric Thresholds | Initialize `Current_Stock_Level`, `Safety_Stock` ($Z \times \sigma_d \times \sqrt{L}$), and `Reorder_Level` ($(d \times L) + SS$) from historical UCI demand velocity. |
| *(Derived)* | `REORDER_REQUESTS` & `INVENTORY_AUDIT_LOG` | All Operational & Audit Columns | **Derived (Runtime Kernel Tables)** | Generated by Triggers / Procedures | Populated dynamically in Phases V–VI during POS transactions and autonomous reorder events. |
