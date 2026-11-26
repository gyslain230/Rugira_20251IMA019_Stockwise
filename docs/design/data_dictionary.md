# Logical Data Dictionary (Third Normal Form — 3NF)

**Project:** StockWise: Multi-Branch Retail Inventory & Automated Reorder System  
**Course:** INSY 8311 — Database Development with PL/SQL  
**Instructor:** Eric Maniraguha  
**Student:** Rugira Gyslain (ID: 20251IMA019)  
**Diagram Reference:** `docs/design/erd.png`  
**Note:** In accordance with Phase II Logical Design guidelines, physical Oracle data types and column sizes are intentionally omitted here and will be specified in Phase IV DDL scripts.

---

## 1. Entity Relationship & Cardinality Matrix (Crow's-Foot Summary)

| Parent Entity | Child Entity | Relationship Verb | Cardinality & Optionality | Referential Rule |
|---|---|---|---|---|
| `CUSTOMERS` | `ORDERS` | places | **Optional One (`0..1`) to Optional Many (`0..*`)** | A registered customer may place zero or many orders; an order may optionally belong to a registered customer (`NULL` allowed for the 135,080 guest POS transactions). |
| `ORDERS` | `ORDER_ITEMS` | contains | **Mandatory One (`1`) to Mandatory Many (`1..*`)** | Every valid order header must contain at least one line item; every line item belongs to exactly one order. |
| `PRODUCTS` | `ORDER_ITEMS` | sold in | **Mandatory One (`1`) to Optional Many (`0..*`)** | Each product SKU may appear in zero or many order line items; each line item references exactly one product. Resolves the $M:N$ relationship between `ORDERS` and `PRODUCTS`. |
| `SUPPLIERS` | `PRODUCTS` | supplies | **Mandatory One (`1`) to Optional Many (`0..*`)** | Each supplier supplies zero or many catalog products; every active product is sourced from one primary supplier. |
| `PRODUCTS` | `REORDER_REQUESTS` | triggers | **Mandatory One (`1`) to Optional Many (`0..*`)** | A product may generate zero or many automated replenishment requisitions over time; each requisition targets one product. |
| `SUPPLIERS` | `REORDER_REQUESTS` | fulfills reorder | **Mandatory One (`1`) to Optional Many (`0..*`)** | Each supplier receives zero or many purchase requisitions; each requisition is routed to one supplier. |
| `PRODUCTS` | `INVENTORY_AUDIT_LOG` | audited in | **Mandatory One (`1`) to Optional Many (`0..*`)** | A product may have zero or many historical audit records; every audit log entry tracks one specific product. |

---

## 2. Entity-by-Entity Attribute Specifications

### Table 1: `CUSTOMERS`
*Stores unique customer accounts derived from the transactional dataset.*

| Column Name | Key Role | Required? | Unique? | Business Meaning & Domain Constraints |
|---|---|---|---|---|
| `Customer_ID` | **Primary Key (PK)** | Yes (Required) | Yes (Unique) | Unique anonymised numeric identifier for a registered customer (sourced from raw `CustomerID`). |
| `Customer_Name` | Attribute | Yes (Required) | No | Anonymised customer display label (e.g., `Customer-17850`) preserving privacy compliance. |
| `Country_Name` | Attribute | Yes (Required) | No | Standardized country where the customer account is registered (e.g., `United Kingdom`, `Ireland`, `Germany`). |
| `Created_Date` | Attribute | Yes (Required) | No | Date the customer account was first recorded in the system (derived from earliest invoice timestamp). |

---

### Table 2: `SUPPLIERS`
*Stores external wholesale vendors and lead-time parameters used in reorder calculations.*

| Column Name | Key Role | Required? | Unique? | Business Meaning & Domain Constraints |
|---|---|---|---|---|
| `Supplier_ID` | **Primary Key (PK)** | Yes (Required) | Yes (Unique) | Surrogate unique identifier for each approved wholesale supplier. |
| `Supplier_Name` | Attribute | Yes (Required) | Yes (Unique) | Legal or trading name of the vendor organization. |
| `Contact_Email` | Attribute | Yes (Required) | No | Official procurement email address where approved purchase requisitions are dispatched. |
| `Lead_Time_Days` | Attribute | Yes (Required) | No | Average delivery turnaround time in whole days ($L > 0$) required by the supplier to fulfill an order. |
| `Is_Active` | Attribute | Yes (Required) | No | Operational status flag (`1` = Active vendor, `0` = Deactivated vendor blocked from receiving new orders). |

---

### Table 3: `PRODUCTS`
*Central inventory master catalog holding merchandise definitions, pricing, and dynamic stock thresholds.*

| Column Name | Key Role | Required? | Unique? | Business Meaning & Domain Constraints |
|---|---|---|---|---|
| `Product_ID` | **Primary Key (PK)** | Yes (Required) | Yes (Unique) | Surrogate unique identifier for each merchandise item in the catalog. |
| `Supplier_ID` | **Foreign Key (FK)** | Yes (Required) | No | References `SUPPLIERS(Supplier_ID)`; identifies the primary vendor responsible for restocking this product. |
| `Stock_Code` | Candidate Key | Yes (Required) | Yes (Unique) | Standardized uppercase business SKU code (sourced from raw `StockCode`, e.g., `85123A`). |
| `Description` | Attribute | Yes (Required) | No | Canonical, trimmed product title describing the item (sourced from raw `Description`). |
| `Unit_Price` | Attribute | Yes (Required) | No | Current standard catalog selling price per unit in GBP ($\ge 0$). |
| `Current_Stock_Level` | Attribute | Yes (Required) | No | Real-time quantity of physical units currently available in inventory ($\ge 0$). |
| `Reorder_Level` | Attribute | Yes (Required) | No | Calculated replenishment threshold $R = (d \times L) + SS$; triggers an automatic reorder when breached. |
| `Safety_Stock` | Attribute | Yes (Required) | No | Buffer inventory reserve $SS = Z \times \sigma_d \times \sqrt{L}$ held to prevent stockouts during lead time. |
| `Is_Active` | Attribute | Yes (Required) | No | Soft-delete status flag (`1` = Active product available for sale, `0` = Discontinued/obsolete item). |

---

### Table 4: `ORDERS`
*Records sales transaction headers, customer linkage, timestamps, and order lifecycle states.*

| Column Name | Key Role | Required? | Unique? | Business Meaning & Domain Constraints |
|---|---|---|---|---|
| `Order_ID` | **Primary Key (PK)** | Yes (Required) | Yes (Unique) | Surrogate unique identifier for each sales or cancellation order header. |
| `Customer_ID` | **Foreign Key (FK)** | No (Optional) | No | References `CUSTOMERS(Customer_ID)`; nullable to accommodate unregistered guest POS transactions. |
| `Invoice_Number` | Candidate Key | Yes (Required) | Yes (Unique) | Original business invoice code (sourced from raw `InvoiceNo`, e.g., `536365` or `C536379`). |
| `Order_Date` | Attribute | Yes (Required) | No | Exact date and time when the order was placed at checkout (sourced from raw `InvoiceDate`). |
| `Total_Amount` | Attribute | Yes (Required) | No | Total monetary value of the order summed across all associated `ORDER_ITEMS` subtotals. |
| `Order_Status` | Attribute | Yes (Required) | No | Lifecycle status of the transaction (`COMPLETED`, `PENDING`, or `CANCELLED`). |

---

### Table 5: `ORDER_ITEMS`
*Associative junction table resolving the Many-to-Many ($M:N$) relationship between `ORDERS` and `PRODUCTS`.*

| Column Name | Key Role | Required? | Unique? | Business Meaning & Domain Constraints |
|---|---|---|---|---|
| `OrderItem_ID` | **Primary Key (PK)** | Yes (Required) | Yes (Unique) | Surrogate unique identifier for each individual line item within an order. |
| `Order_ID` | **Foreign Key (FK)** | Yes (Required) | No | References `ORDERS(Order_ID)`; links the line item to its parent sales order header. |
| `Product_ID` | **Foreign Key (FK)** | Yes (Required) | No | References `PRODUCTS(Product_ID)`; identifies the specific product SKU sold on this line. |
| `Quantity` | Attribute | Yes (Required) | No | Number of units of the product purchased (or returned) in this line item (sourced from raw `Quantity`). |
| `Unit_Price` | Attribute | Yes (Required) | No | Historical unit selling price locked at the time of the transaction (sourced from raw `UnitPrice`). |
| `Subtotal` | Attribute | Yes (Required) | No | Computed line-item monetary total (`Quantity * Unit_Price`). |

---

### Table 6: `REORDER_REQUESTS`
*Stores automated purchase requisitions generated when product stock falls to or below `Reorder_Level`.*

| Column Name | Key Role | Required? | Unique? | Business Meaning & Domain Constraints |
|---|---|---|---|---|
| `Reorder_ID` | **Primary Key (PK)** | Yes (Required) | Yes (Unique) | Surrogate unique identifier for each purchase replenishment requisition. |
| `Product_ID` | **Foreign Key (FK)** | Yes (Required) | No | References `PRODUCTS(Product_ID)`; identifies the low-stock item requiring replenishment. |
| `Supplier_ID` | **Foreign Key (FK)** | Yes (Required) | No | References `SUPPLIERS(Supplier_ID)`; identifies the vendor fulfilling the replenishment order. |
| `Quantity_Requested` | Attribute | Yes (Required) | No | Recommended replenishment volume ($> 0$), calculated using the Economic Order Quantity ($EOQ$) model. |
| `Request_Date` | Attribute | Yes (Required) | No | Timestamp when the database trigger or inventory manager generated the requisition. |
| `Approved_Date` | Attribute | No (Optional) | No | Timestamp when the Purchasing Officer authorized the requisition (`NULL` while `PENDING`). |
| `Status` | Attribute | Yes (Required) | No | Workflow state of the replenishment order (`PENDING`, `APPROVED`, `FULFILLED`, or `CANCELLED`). |

---

### Table 7: `INVENTORY_AUDIT_LOG`
*Append-only compliance and security ledger recording every stock balance or price modification.*

| Column Name | Key Role | Required? | Unique? | Business Meaning & Domain Constraints |
|---|---|---|---|---|
| `Audit_ID` | **Primary Key (PK)** | Yes (Required) | Yes (Unique) | Surrogate unique sequence identifier for each logged inventory event. |
| `Product_ID` | **Foreign Key (FK)** | Yes (Required) | No | References `PRODUCTS(Product_ID)`; identifies the product whose stock or price was modified. |
| `Action_Type` | Attribute | Yes (Required) | No | Category of inventory event (`SALE_DEDUCTION`, `RESTOCK_RECEIPT`, `PRICE_UPDATE`, or `MANUAL_ADJUSTMENT`). |
| `Old_Stock_Level` | Attribute | No (Optional) | No | Physical stock count immediately prior to the transaction (`NULL` if only price changed). |
| `New_Stock_Level` | Attribute | No (Optional) | No | Physical stock count immediately after the transaction (`NULL` if only price changed). |
| `Old_Unit_Price` | Attribute | No (Optional) | No | Catalog unit price prior to modification (`NULL` if only stock changed). |
| `New_Unit_Price` | Attribute | No (Optional) | No | Catalog unit price after modification (`NULL` if only stock changed). |
| `Changed_By` | Attribute | Yes (Required) | No | Database user or application module executing the change (`USER` / session context). |
| `Changed_At` | Attribute | Yes (Required) | No | Exact system timestamp (`SYSTIMESTAMP`) when the modification occurred. |
