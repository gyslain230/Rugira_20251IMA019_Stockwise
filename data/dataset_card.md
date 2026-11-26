# Dataset Card — Online Retail Transactional Dataset

**Project:** StockWise: Multi-Branch Retail Inventory & Automated Reorder System  
**Course:** INSY 8311 — Database Development with PL/SQL  
**Instructor:** Eric Maniraguha  
**Student:** Rugira Gyslain (ID: 20251IMA019)  
**Academic Year:** 2026–2027 (Semester I)  
**Raw File Location:** `data/raw/Online Retail.xlsx` *(stored unmodified as downloaded; read-only)*

---

## 1. Dataset Metadata & Provenance

| Attribute | Description |
|---|---|
| **Dataset Title** | Online Retail Transactional Dataset |
| **Source Repository** | UCI Machine Learning Repository (Dataset ID: 352) |
| **Source Link** | https://archive.ics.uci.edu/dataset/352/online+retail |
| **Original Author / Donor** | Dr. Daqing Chen, School of Engineering, London South Bank University, UK |
| **Licence** | Creative Commons Attribution 4.0 International (**CC BY 4.0**) — permits academic, educational, and commercial use with attribution |
| **File Format** | Microsoft Excel Open XML Workbook (`.xlsx`, single worksheet named `Online Retail`, 8 columns) |
| **File Size** | **23,715,344 bytes (22.62 MB)** |
| **Record & Column Count** | **541,909 rows** $\times$ **8 columns** (exceeds the 500-record minimum requirement) |
| **Transaction Date Window** | **December 1, 2010 (08:26)** to **December 9, 2011 (12:50)** |
| **Date Collected / Published** | Compiled and donated to UCI on **November 6, 2015**; retrieved for StockWise Phase II on **November 26, 2026** |
| **Anonymisation Status** | **Fully anonymised at source.** All customer identities are represented solely by 5-digit pseudonymous numeric codes (`CustomerID`, e.g., `17850`, `13047`). The dataset contains zero personal names, phone numbers, email addresses, street addresses, or national identification numbers. |
| **What One Record Represents** | One **invoice line item** — a single product SKU (`StockCode`) purchased, returned, or adjusted within a specific retail transaction (`InvoiceNo`) at a recorded timestamp (`InvoiceDate`), capturing unit quantity (`Quantity`), unit selling price in GBP (`UnitPrice`), anonymised customer account (`CustomerID`), and customer destination country (`Country`). |

---

## 2. Raw Schema Overview (`Online Retail.xlsx`)

| # | Raw Column Name | Inferred Raw Type | Sample Raw Values | Domain Meaning |
|---|---|---|---|---|
| 1 | `InvoiceNo` | Text / Alphanumeric (`object`) | `536365`, `C536379`, `A563185` | 6-digit transaction number; prefixed with `C` for cancellations or `A` for bad-debt adjustments |
| 2 | `StockCode` | Text / Alphanumeric (`object`) | `85123A`, `71053`, `POST`, `DOT` | 5-digit product SKU (sometimes followed by a variant letter) or non-merchandise service code |
| 3 | `Description` | Text (`object`) | `WHITE HANGING HEART T-LIGHT HOLDER` | Product item name or warehouse adjustment note |
| 4 | `Quantity` | Integer (`int64`) | `6`, `32`, `-1`, `-12` | Units sold per line item (negative values indicate returns/cancellations/write-offs) |
| 5 | `InvoiceDate` | Datetime (`datetime64[ns]`) | `2010-12-01 08:26:00` | Date and minute-level timestamp when the invoice was generated |
| 6 | `UnitPrice` | Decimal (`float64`) | `2.55`, `3.39`, `0.00` | Selling price per single unit in British Pounds Sterling (£) |
| 7 | `CustomerID` | Floating-point (`float64`) | `17850.0`, `13047.0`, `NaN` | Anonymised 5-digit customer identifier (stored as float due to `NaN` nulls) |
| 8 | `Country` | Text (`object`) | `United Kingdom`, `Germany`, `EIRE` | Country where the customer account is registered |

---

## 3. Data Quality Audit Report (Unmodified Raw File)

> **Audit Policy:** In accordance with Phase II requirements, **zero edits** were made to `data/raw/Online Retail.xlsx`. All anomalies below were profiled programmatically and documented with exact record counts to serve as the Phase IV ETL cleaning checklist.

### 3.1 Missing & Null Values
* **Missing `CustomerID`:** **135,080 rows** (**24.93%** of all 541,909 rows) contain `NULL` (`NaN`) in `CustomerID`, representing unregistered guest checkouts or internal warehouse stock adjustments.
* **Missing `Description`:** **1,454 rows** (**0.27%**) contain `NULL` (`NaN`) in `Description`.
* **Co-occurring Nulls:** All **1,454 rows** with missing `Description` also have missing `CustomerID` (and `0.00` `UnitPrice`).
* **Complete Columns:** `InvoiceNo`, `StockCode`, `Quantity`, `InvoiceDate`, and `Country` have **0 missing values**.

### 3.2 Duplicate Records
* **Exact Full-Row Duplicates (all 8 columns identical):** **5,268 duplicate rows** (caused by double-scanned line items on the same invoice timestamp).
* **Near-Duplicate Line Items (identical `InvoiceNo`, `StockCode`, `Quantity`, `UnitPrice`, `CustomerID`):** **5,271 rows**.

### 3.3 Transaction Prefix, Quantity & Price Anomalies
* **Cancelled Invoices (`InvoiceNo` starting with `'C'`):** **9,288 line-item rows** spanning **3,836 unique cancellation invoices**.
* **Bad-Debt Adjustment Invoices (`InvoiceNo` starting with `'A'`):** **3 line-item rows** (`A563185`, `A563186`, `A563187`).
* **Negative Quantities (`Quantity < 0`):** **10,624 rows** total — consisting of **9,288** customer order cancellations (`C`-prefixed invoices) and **1,336** negative-quantity stock write-offs/damage adjustments without a `'C'` prefix.
* **Extreme Outlier Quantities (`|Quantity| >= 10,000`):** **5 rows** (e.g., `+80,995` and `-80,995` on `StockCode 23843`; `+74,215` and `-74,215` on `StockCode 23166`).
* **Zero Unit Prices (`UnitPrice = 0.00`):** **2,515 rows** (promotional free items, sample giveaways, or unpriced inventory checks).
* **Negative Unit Prices (`UnitPrice < 0`):** **2 rows** (`-£11,062.06` each, representing accounting bad-debt write-offs).
* **Sub-Penny Fractional Prices (`> 2` decimal places):** **4 rows** (e.g., `0.001`).

### 3.4 SKU (`StockCode`), Description & Geographic Naming Inconsistencies
* **Non-Merchandise Operational `StockCode`s:** **2,995 rows** use non-product service/fee codes instead of standard 5-digit merchandise SKUs, including `POST` (**1,256** postage charges), `DOT` (**710** Dotcom postage), `M` (**571** manual adjustments), `C2` (**144** carriage), `D` (**77** discounts), `S` (**63** samples), `BANK CHARGES` (**37**), `AMAZONFEE` (**34**), `CRUK` (**16** donations), and `gift_0001_*` gift vouchers (**27**).
* **Case-Sensitivity Variants in `StockCode`:** **4,070** raw distinct `StockCode` values collapse to **3,958** unique codes after uppercase trimming (**112 case-variant duplicates**, e.g., `85123a` vs. `85123A`).
* **Multiple Descriptions per `StockCode`:** **647 distinct `StockCode`s** map to **2 or more distinct trimmed `Description` strings** (caused by punctuation edits, spelling revisions, or temporary warehouse status notes).
* **Leading/Trailing Whitespace in `Description`:** **113,452 rows** contain leading or trailing spaces in `Description`.
* **Lowercase Warehouse Status Notes in `Description`:** **3,036 rows** contain lowercase diagnostic notes (e.g., `damages`, `check`, `lost`, `found`, `?`, `sold as set on dotcom`) rather than formal product titles.
* **Non-Standard / Ambiguous `Country` Labels:** **9,519 rows** across **5** non-ISO or ambiguous country labels: `EIRE` (**8,196** rows — archaic label for Ireland), `Channel Islands` (**758** rows), `Unspecified` (**446** rows), `European Community` (**61** rows), and `RSA` (**58** rows — Republic of South Africa).
* **Customers Mapped to Multiple Countries:** **8 distinct `CustomerID`s** appear under **2 different `Country` values** across different invoices.
