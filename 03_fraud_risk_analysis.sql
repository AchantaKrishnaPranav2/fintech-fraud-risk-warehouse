USE fintech_risk_dw;

-- Query 1: Chargeback Loss in Basis Points (bps) by Merchant Category
SELECT 
    m.category,
    COUNT(*) AS total_txns,
    SUM(f.is_fraud) AS fraud_txns,
    ROUND(AVG(f.is_fraud) * 100, 3) AS txn_fraud_rate_pct,
    ROUND(SUM(f.amt), 2) AS total_gmv,
    ROUND(SUM(CASE WHEN f.is_fraud = 1 THEN f.amt ELSE 0 END), 2) AS fraud_loss_usd,
    ROUND((SUM(CASE WHEN f.is_fraud = 1 THEN f.amt ELSE 0 END) / SUM(f.amt)) * 10000, 1) AS fraud_loss_bps
FROM fact_transactions f
JOIN dim_merchants m ON f.merchant_id = m.merchant_id
GROUP BY m.category
ORDER BY fraud_loss_bps DESC;

-- Query 2: Rapid-Fire Velocity Attack Detection (3+ transactions within 15 minutes)
WITH velocity_calc AS (
    SELECT 
        trans_num,
        customer_id,
        trans_ts,
        amt,
        is_fraud,
        TIMESTAMPDIFF(
            MINUTE, 
            LAG(trans_ts, 2) OVER (PARTITION BY customer_id ORDER BY trans_ts), 
            trans_ts
        ) AS mins_for_3_txns
    FROM fact_transactions
)
SELECT 
    CASE 
        WHEN mins_for_3_txns IS NOT NULL AND mins_for_3_txns <= 15 THEN 'High Velocity (3+ txns <= 15m)'
        WHEN mins_for_3_txns IS NOT NULL AND mins_for_3_txns <= 60 THEN 'Moderate Velocity (3+ txns <= 1h)'
        ELSE 'Normal Cadence'
    END AS velocity_segment,
    COUNT(*) AS txn_count,
    SUM(is_fraud) AS fraud_count,
    ROUND(AVG(is_fraud) * 100, 2) AS fraud_rate_pct,
    ROUND(AVG(amt), 2) AS avg_ticket_usd
FROM velocity_calc
GROUP BY velocity_segment
ORDER BY fraud_rate_pct DESC;

-- Query 3: 3-Sigma Spending Spike Detection (Z-Score Window Function)
WITH customer_baseline AS (
    SELECT 
        f.trans_num,
        f.customer_id,
        m.category,
        f.amt,
        f.is_fraud,
        AVG(f.amt) OVER (PARTITION BY f.customer_id) AS cust_avg_amt,
        STDDEV(f.amt) OVER (PARTITION BY f.customer_id) AS cust_std_amt
    FROM fact_transactions f
    JOIN dim_merchants m ON f.merchant_id = m.merchant_id
)
SELECT 
    CASE 
        WHEN cust_std_amt > 0 AND (amt - cust_avg_amt) / cust_std_amt >= 3.0 THEN '3+ Sigma Anomaly'
        WHEN cust_std_amt > 0 AND (amt - cust_avg_amt) / cust_std_amt >= 2.0 THEN '2-3 Sigma Elevated'
        ELSE 'Within Normal Spend'
    END AS spend_zscore_tier,
    COUNT(*) AS total_txns,
    SUM(is_fraud) AS fraud_txns,
    ROUND(AVG(is_fraud) * 100, 2) AS fraud_rate_pct
FROM customer_baseline
GROUP BY spend_zscore_tier
ORDER BY fraud_rate_pct DESC;

-- Query 4: Geospatial Distance Analysis (Cardholder Home vs. Merchant GPS)
SELECT 
    CASE 
        WHEN dist_miles <= 25 THEN '0-25 mi (Local)'
        WHEN dist_miles <= 60 THEN '25-60 mi (Regional)'
        ELSE '60+ mi (Out-of-Area)'
    END AS distance_band,
    COUNT(*) AS total_txns,
    ROUND(AVG(is_fraud) * 100, 3) AS fraud_rate_pct,
    ROUND(SUM(CASE WHEN is_fraud = 1 THEN amt ELSE 0 END), 2) AS fraud_loss_usd
FROM (
    SELECT 
        f.amt,
        f.is_fraud,
        ST_Distance_Sphere(
            POINT(c.home_long, c.home_lat),
            POINT(f.merch_long, f.merch_lat)
        ) / 1609.344 AS dist_miles
    FROM fact_transactions f
    JOIN dim_cardholders c ON f.customer_id = c.customer_id
) geo
GROUP BY distance_band
ORDER BY fraud_rate_pct DESC;

-- Query 5: Top 3 Highest-Fraud Merchants per Category (DENSE_RANK)
WITH merch_stats AS (
    SELECT 
        m.category,
        m.merchant_name,
        COUNT(*) AS total_txns,
        SUM(f.is_fraud) AS fraud_txns,
        ROUND(SUM(CASE WHEN f.is_fraud = 1 THEN f.amt ELSE 0 END), 2) AS fraud_loss_usd,
        DENSE_RANK() OVER (
            PARTITION BY m.category 
            ORDER BY SUM(CASE WHEN f.is_fraud = 1 THEN f.amt ELSE 0 END) DESC
        ) AS category_loss_rank
    FROM fact_transactions f
    JOIN dim_merchants m ON f.merchant_id = m.merchant_id
    GROUP BY m.category, m.merchant_name
)
SELECT *
FROM merch_stats
WHERE category_loss_rank <= 3
ORDER BY category, category_loss_rank;