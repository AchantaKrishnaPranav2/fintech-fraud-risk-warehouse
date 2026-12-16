# US FinTech Transaction Fraud & Chargeback Risk Warehouse

An end-to-end **SQL Data Engineering & Fraud Risk Analytics** project built in **MySQL 8.0**. This repository transforms **1,296,675 raw credit card transactions ($91.22M GMV)** into a PCI-masked **Star Schema data warehouse** and executes production-style behavioral, statistical, and geospatial SQL queries to quantify chargeback exposure in **basis points (bps)** and design high-precision fraud prevention rules.

---

## Architecture & Data Model

Raw transaction logs are ingested into a staging layer (`stg_transactions`), deduplicated, hashed for PCI-DSS compliance (`SHA2` truncation on card numbers), and normalized into an indexed Star Schema (`fintech_risk_dw`):

![Star Schema EER Diagram](erd_diagram.png)

* **`fact_transactions` (1,296,675 rows):** Grain = 1 authorized card transaction (`trans_num`), indexed via composite keys `(customer_id, trans_ts)` and `(merchant_id, is_fraud)` for sub-second window partitioning.
* **`dim_cardholders` (983 rows):** Deduplicated cardholder profiles (`ROW_NUMBER()`) segmented by US state, age cohort, home coordinates, and urban/suburban/rural market tiers.
* **`dim_merchants` (700 rows):** Normalized merchant entities across 14 retail and card-not-present (CNP) e-commerce categories.

---

## Executive Findings & Risk Metrics

Across **$91,222,428.90** in total GMV, fraudulent chargebacks totaled **$3,988,088.61** (**7,506 transactions** | **0.58%** transaction fraud rate | **437.2 bps** portfolio loss rate).

### 1. Chargeback Exposure by Merchant Category (Basis Points)
Card-not-present online channels (`shopping_net` and `misc_net`) generate **61.2% ($2.44M)** of total dollar losses despite representing only **12.4%** of transaction volume:

| Merchant Category | Total Txns | Fraud Txns | Fraud Rate | Total GMV | Fraud Loss ($) | Loss Rate (bps) |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: |
| **`shopping_net`** | 97,543 | 1,713 | 1.756% | $8,625,149.68 | $1,711,723.71 | **1,984.6 bps** |
| **`misc_net`** | 63,287 | 915 | 1.446% | $5,117,709.26 | $729,266.76 | **1,425.0 bps** |
| **`shopping_pos`** | 116,672 | 843 | 0.723% | $9,307,993.61 | $739,245.09 | **794.2 bps** |
| **`grocery_pos`** | 123,638 | 1,743 | 1.410% | $14,460,822.38 | $543,797.90 | **376.0 bps** |
| **`entertainment`** | 94,014 | 233 | 0.248% | $6,036,678.56 | $117,323.79 | **194.4 bps** |

### 2. Behavioral Velocity Attacks (`LAG` Window Function)
Tracking time elapsed across rolling 3-transaction windows per cardholder (`LAG(trans_ts, 2)`) reveals card-testing and automated bot bursts:

| Velocity Cadence | Total Txns | Fraud Txns | Fraud Rate | Avg Ticket | Risk Lift vs. Baseline |
| :--- | ---: | ---: | ---: | ---: | ---: |
| **High Velocity (`3+ txns <= 15m`)** | 2,639 | 205 | **7.77%** | $112.28 | **15.9x** |
| **Moderate Velocity (`3+ txns <= 1h`)** | 26,805 | 1,054 | **3.93%** | $87.52 | **8.0x** |
| **Normal Cadence** | 1,267,231 | 6,247 | **0.49%** | $69.90 | 1.0x (Baseline) |

### 3. Personalized Spend Anomalies (`3-Sigma` Z-Score Partitioning)
Comparing each transaction against the cardholder's personal historical mean and standard deviation (`AVG() OVER` / `STDDEV() OVER`) delivers the strongest precision-recall trade-off:

| Cardholder Spend Z-Score Tier | Total Txns | % of Volume | Fraud Txns | Fraud Rate | Share of All Fraud Captured |
| :--- | ---: | ---: | ---: | ---: | ---: |
| **`3+ Sigma Anomaly`** | 18,748 | 1.45% | 3,180 | **16.96%** | **42.4%** (**62.8x** lift) |
| **`2-3 Sigma Elevated`** | 8,661 | 0.67% | 875 | **10.10%** | **11.7%** (**37.4x** lift) |
| **Within Normal Spend (`< 2 Sigma`)** | 1,269,266 | 97.89% | 3,451 | **0.27%** | 46.0% |

### 4. Geospatial Distance Check (`ST_Distance_Sphere`)
Haversine distance between cardholder home coordinates and merchant GPS coordinates showed minimal differentiation across bands (`0–25 mi`: **0.554%**, `25–60 mi`: **0.583%**, `60+ mi`: **0.582%**), confirming that static home-to-merchant distance triggers excessive false declines compared to behavioral Z-score and velocity rules.

---

## Actionable Risk & Product Recommendations

1. **Deploy Dynamic Step-Up 3DS Authentication on High-Risk E-Commerce (`shopping_net` & `misc_net`):** Require biometric/OTP 3D Secure verification whenever an online transaction exceeds **$2\sigma$** of the cardholder's historical baseline—capturing **54.0% of all fraud** while adding friction to just **2.11%** of legitimate swipes.
2. **Enforce Velocity Circuit Breakers:** Trigger an automated soft-decline + SMS confirmation when a single card records **3+ authorizations within 15 minutes** (**7.77%** fraud probability, **$112.28** average ticket).
3. **Retire Static Distance-Only Decline Rules:** Replace broad out-of-area distance blocks (`60+ mi`) with behavioral anomaly scoring to recover legitimate travel and commuter GMV without increasing chargeback exposure.
4. **Targeted Merchant Underwriting Reviews:** Audit top loss-concentrated merchants identified via `DENSE_RANK()`—led by `Kozey-Boehm` (**$48,190**), `Cormier LLC` (**$44,846**), and `Jast Ltd` (**$42,560**)—for compromised checkout endpoints or BIN-attack exposure.

---

## Repository Structure

```text
├── 01_staging_load.sql          # Schema initialization & high-speed bulk CSV ingestion
├── 02_star_schema_elt.sql       # SHA-256 PII masking, deduplication, Star Schema & indexing
├── 03_fraud_risk_analysis.sql   # 5 analytical SQL queries (bps, LAG velocity, Z-score, GIS, DENSE_RANK)
├── erd_diagram.png              # Reverse-engineered MySQL Workbench Star Schema ERD
└── results/                     # Exported CSV query outputs
    ├── q1_category_bps.csv
    ├── q2_velocity.csv
    ├── q3_zscore_spikes.csv
    ├── q4_geo_distance.csv
    └── q5_top_merchants.csv