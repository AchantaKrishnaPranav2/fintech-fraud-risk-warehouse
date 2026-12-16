-- 1. Create Database & Enable Server-Side Local Infile
CREATE DATABASE IF NOT EXISTS fintech_risk_dw;
USE fintech_risk_dw;
SET GLOBAL local_infile = 1;

-- 2. Create Staging Table
DROP TABLE IF EXISTS stg_transactions;

CREATE TABLE stg_transactions (
    row_id INT,
    trans_date_trans_time VARCHAR(30),
    cc_num VARCHAR(30),
    merchant VARCHAR(150),
    category VARCHAR(100),
    amt VARCHAR(30),
    first_name VARCHAR(100),
    last_name VARCHAR(100),
    gender CHAR(5),
    street VARCHAR(255),
    city VARCHAR(100),
    state VARCHAR(10),
    zip VARCHAR(20),
    lat VARCHAR(30),
    `long` VARCHAR(30),
    city_pop VARCHAR(30),
    job VARCHAR(150),
    dob VARCHAR(30),
    trans_num VARCHAR(50),
    unix_time VARCHAR(30),
    merch_lat VARCHAR(30),
    merch_long VARCHAR(30),
    is_fraud VARCHAR(10)
);

-- 3. Bulk-Load fraudTrain.csv (Note: Use forward slashes C:/data/...)
LOAD DATA LOCAL INFILE 'C:/data/fraudTrain.csv'
INTO TABLE stg_transactions
FIELDS TERMINATED BY ',' 
ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 ROWS;

-- 4. Verify Row Count (~1,296,675 rows)
SELECT COUNT(*) AS loaded_rows FROM stg_transactions;