USE fintech_risk_dw;

-- 1. Index staging join columns so the 1.29M-row lookup is instant
ALTER TABLE stg_transactions ADD INDEX idx_stg_merch (merchant(100), category(50));

-- 2. Recreate fact_transactions with NO secondary indexes or FKs during bulk load
DROP TABLE IF EXISTS fact_transactions;

CREATE TABLE fact_transactions (
    trans_num VARCHAR(40) PRIMARY KEY,
    customer_id CHAR(16) NOT NULL,
    merchant_id INT NOT NULL,
    trans_ts DATETIME NOT NULL,
    amt DECIMAL(10, 2) NOT NULL,
    merch_lat DECIMAL(10, 6),
    merch_long DECIMAL(10, 6),
    is_fraud TINYINT(1) NOT NULL
);

-- 3. Bulk insert in two 650k-row batches to keep InnoDB undo logs tiny
INSERT INTO fact_transactions (
    trans_num, customer_id, merchant_id, trans_ts, amt, merch_lat, merch_long, is_fraud
)
SELECT 
    TRIM(s.trans_num),
    LEFT(SHA2(TRIM(s.cc_num), 256), 16),
    m.merchant_id,
    STR_TO_DATE(TRIM(s.trans_date_trans_time), '%Y-%m-%d %H:%i:%s'),
    CAST(TRIM(s.amt) AS DECIMAL(10, 2)),
    CAST(TRIM(s.merch_lat) AS DECIMAL(10, 6)),
    CAST(TRIM(s.merch_long) AS DECIMAL(10, 6)),
    CAST(TRIM(s.is_fraud) AS UNSIGNED)
FROM stg_transactions s
JOIN dim_merchants m 
  ON TRIM(REPLACE(s.merchant, 'fraud_', '')) = m.merchant_name
 AND TRIM(s.category) = m.category
WHERE s.row_id <= 650000;

INSERT INTO fact_transactions (
    trans_num, customer_id, merchant_id, trans_ts, amt, merch_lat, merch_long, is_fraud
)
SELECT 
    TRIM(s.trans_num),
    LEFT(SHA2(TRIM(s.cc_num), 256), 16),
    m.merchant_id,
    STR_TO_DATE(TRIM(s.trans_date_trans_time), '%Y-%m-%d %H:%i:%s'),
    CAST(TRIM(s.amt) AS DECIMAL(10, 2)),
    CAST(TRIM(s.merch_lat) AS DECIMAL(10, 6)),
    CAST(TRIM(s.merch_long) AS DECIMAL(10, 6)),
    CAST(TRIM(s.is_fraud) AS UNSIGNED)
FROM stg_transactions s
JOIN dim_merchants m 
  ON TRIM(REPLACE(s.merchant, 'fraud_', '')) = m.merchant_name
 AND TRIM(s.category) = m.category
WHERE s.row_id > 650000;

-- 4. Build Foreign Keys & Composite Indexes in a single fast pass
ALTER TABLE fact_transactions
    ADD CONSTRAINT fk_fact_cust FOREIGN KEY (customer_id) REFERENCES dim_cardholders(customer_id),
    ADD CONSTRAINT fk_fact_merch FOREIGN KEY (merchant_id) REFERENCES dim_merchants(merchant_id),
    ADD INDEX idx_cust_time (customer_id, trans_ts),
    ADD INDEX idx_merch_fraud (merchant_id, is_fraud);

-- 5. Verify final row counts across all 3 Star Schema tables
SELECT 
    (SELECT COUNT(*) FROM dim_cardholders) AS cardholders,
    (SELECT COUNT(*) FROM dim_merchants) AS merchants,
    (SELECT COUNT(*) FROM fact_transactions) AS transactions;