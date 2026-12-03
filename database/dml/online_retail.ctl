-- ============================================================================
-- Student Name : Rugira Gyslain | Student ID : 20251IMA019 | Group : [UPDATE]
-- Project      : StockWise - Multi-Branch Retail Inventory & Automated Reorder
-- File         : database/dml/online_retail.ctl (SQL*Loader Control File)
-- Usage        : sqlldr userid=gyslain_admin/gyslain@//localhost:1521/tue_20251ima019_gyslain_sw_db.rvslabs.io control=database\dml\online_retail.ctl direct=true
-- ============================================================================
OPTIONS (SKIP=1, ERRORS=1000, DIRECT=TRUE)
LOAD DATA
CHARACTERSET UTF8
INFILE 'data/raw/online_retail.csv'
TRUNCATE
INTO TABLE stg_online_retail
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
TRAILING NULLCOLS
(
    invoice_no    CHAR(50),
    stock_code    CHAR(50),
    description   CHAR(500),
    quantity      CHAR(50),
    invoice_date  CHAR(50),
    unit_price    CHAR(50),
    customer_id   CHAR(50),
    country       CHAR(100)
)
