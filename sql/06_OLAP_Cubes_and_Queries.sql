-- =============================================================
-- Author : Kingbert Novrian Suwono (2802434655) | ISYS6932003 Enterprise Data Warehouse
-- OLAP cubes (analytical datasets) on bank_dw + sample OLAP operations
-- Target DBMS : MySQL 8.0  |  run after 05
-- =============================================================
USE bank_dw;

-- -------------------------------------------------------------
-- CUBE 1: Transaction Activity Cube
-- Stakeholder : Retail Banking Operations (branch network & payments)
-- Dimensions  : Date (Year > Quarter > Month), Branch (Region > District),
--               Transaction Profile (Direction > Channel > Category)
-- Measures    : Transaction Value, Transaction Count, Net Flow, Negative-balance Postings
--               (derived: Average Ticket = value / count)
-- -------------------------------------------------------------
DROP VIEW IF EXISTS vw_cube1_transaction_activity;
CREATE VIEW vw_cube1_transaction_activity AS
SELECT d.year_no,
       d.quarter_label,
       d.year_month_label,
       d.month_no,
       d.month_name,
       di.region_name,
       di.district_name,
       p.direction,
       p.channel,
       p.txn_category,
       SUM(f.amount)                AS transaction_value,
       SUM(f.transaction_count)     AS transaction_count,
       SUM(f.signed_amount)         AS net_flow,
       SUM(f.negative_balance_flag) AS negative_balance_postings
FROM fact_transaction f
JOIN dim_date d           ON d.date_key = f.date_key
JOIN dim_district di      ON di.district_key = f.branch_district_key
JOIN dim_trans_profile p  ON p.trans_profile_key = f.trans_profile_key
GROUP BY d.year_no, d.quarter_label, d.year_month_label, d.month_no, d.month_name,
         di.region_name, di.district_name, p.direction, p.channel, p.txn_category;

-- -------------------------------------------------------------
-- CUBE 2: Credit Risk Cube
-- Stakeholder : Credit Risk & Loan Approval
-- Dimensions  : Loan Status (Quality > Status), Loan Term (Band > Months), Branch (Region > District),
--               Client (Gender, Age group), Loan Date (Year), Account (Card held, Users)
-- Measures    : Loan Amount, Loan Count, Bad Loan Count, Monthly Payment,
--               Avg / Min Balance Before Loan, Negative-balance Events
--               (derived: Default Rate = bad loans / loans)
-- -------------------------------------------------------------
DROP VIEW IF EXISTS vw_cube2_credit_risk;
CREATE VIEW vw_cube2_credit_risk AS
SELECT f.loan_id,
       d.full_date        AS loan_date,
       d.year_no          AS loan_year,
       s.loan_quality,
       s.status_code,
       s.status_desc,
       s.contract_state,
       t.term_band,
       t.term_label,
       di.region_name,
       di.district_name,
       di.salary_band,
       di.unemployment_band,
       c.gender,
       c.age_group,
       a.card_held,
       a.user_count,
       a.statement_frequency,
       f.loan_amount,
       f.monthly_payment,
       f.loan_count,
       f.bad_loan_count,
       f.avg_balance_before,
       f.min_balance_before,
       f.negative_balance_events,
       f.months_history_before
FROM fact_loan f
JOIN dim_date d         ON d.date_key = f.loan_date_key
JOIN dim_loan_status s  ON s.loan_status_key = f.loan_status_key
JOIN dim_loan_term t    ON t.loan_term_key = f.loan_term_key
JOIN dim_district di    ON di.district_key = f.branch_district_key
JOIN dim_client c       ON c.client_key = f.client_key
JOIN dim_account a      ON a.account_key = f.account_key;

-- =============================================================
-- Sample OLAP operations
-- =============================================================
-- Q1 ROLL-UP: transaction value from category up to channel, with subtotals per year
SELECT year_no, channel, txn_category, ROUND(SUM(transaction_value) / 1000000, 1) AS value_czk_mn
FROM vw_cube1_transaction_activity
WHERE year_no >= 1996
GROUP BY year_no, channel, txn_category WITH ROLLUP;

-- Q2 SLICE: January only, transaction count by category and year (January withdrawal peak)
SELECT year_no, txn_category, SUM(transaction_count) AS txn_count
FROM vw_cube1_transaction_activity
WHERE month_no = 1
GROUP BY year_no, txn_category
ORDER BY year_no, txn_count DESC;

-- Q3 DICE: card and cash withdrawals, Prague vs north Moravia, 1997-1998
SELECT year_no, region_name, txn_category,
       SUM(transaction_count) AS txn_count,
       ROUND(SUM(transaction_value) / SUM(transaction_count), 0) AS avg_ticket_czk
FROM vw_cube1_transaction_activity
WHERE txn_category IN ('Card withdrawal', 'Cash withdrawal')
  AND region_name IN ('Prague', 'north Moravia')
  AND year_no IN (1997, 1998)
GROUP BY year_no, region_name, txn_category
ORDER BY year_no, region_name, txn_category;

-- Q4 DRILL-DOWN: negative-balance postings from year to region to district (1998)
SELECT region_name, district_name, SUM(negative_balance_postings) AS negative_postings
FROM vw_cube1_transaction_activity
WHERE year_no = 1998
GROUP BY region_name, district_name
HAVING SUM(negative_balance_postings) > 0
ORDER BY negative_postings DESC;

-- Q5 PIVOT: default rate by loan term (rows) and loan quality (columns)
SELECT term_label,
       SUM(CASE WHEN loan_quality = 'Good' THEN loan_count ELSE 0 END) AS good_loans,
       SUM(CASE WHEN loan_quality = 'Bad'  THEN loan_count ELSE 0 END) AS bad_loans,
       ROUND(100.0 * SUM(bad_loan_count) / SUM(loan_count), 1)           AS default_rate_pct
FROM vw_cube2_credit_risk
GROUP BY term_label
ORDER BY term_label;

-- Q6 Default rate by pre-loan behaviour (lowest balance before the loan was granted)
SELECT CASE WHEN min_balance_before < 0 THEN '1 went negative'
            WHEN min_balance_before < 1000 THEN '2 below 1,000'
            ELSE '3 1,000 or more' END AS min_balance_band,
       SUM(loan_count) AS loans, SUM(bad_loan_count) AS bad_loans,
       ROUND(100.0 * SUM(bad_loan_count) / SUM(loan_count), 1) AS default_rate_pct
FROM vw_cube2_credit_risk
GROUP BY min_balance_band
ORDER BY min_balance_band;
