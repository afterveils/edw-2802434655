-- =============================================================
-- Author : Kingbert Novrian Suwono (2802434655) | ISYS6932003 Enterprise Data Warehouse
-- Load the FULL PKDD'99 Financial (Berka) dataset into the 3NF OLTP database
--   Step 1: raw .asc files -> staging tables (bank_staging), as delivered by the bank
--   Step 2: clean, decode and normalise into bank_oltp
-- Requirements: MySQL 8.0, client started with --local-infile=1, server local_infile=ON,
--               the 8 .asc files in a folder named data/ next to this script.
-- Run after 01 and 02 (02 supplies the reference tables; this script replaces its sample rows).
-- =============================================================
DROP DATABASE IF EXISTS bank_staging;
CREATE DATABASE bank_staging;
USE bank_staging;

CREATE TABLE stg_account (account_id INT, district_id INT, frequency VARCHAR(20), date_yymmdd VARCHAR(6));
CREATE TABLE stg_client  (client_id INT, birth_number VARCHAR(6), district_id INT);
CREATE TABLE stg_disp    (disp_id INT, client_id INT, account_id INT, disp_type VARCHAR(10));
CREATE TABLE stg_card    (card_id INT, disp_id INT, card_type VARCHAR(10), issued VARCHAR(20));
CREATE TABLE stg_loan    (loan_id INT, account_id INT, date_yymmdd VARCHAR(6), amount DECIMAL(12,2),
                          duration INT, payments DECIMAL(12,2), status CHAR(1));
CREATE TABLE stg_order   (order_id INT, account_id INT, bank_to VARCHAR(2), account_to VARCHAR(10),
                          amount DECIMAL(12,2), k_symbol VARCHAR(15));
CREATE TABLE stg_trans   (trans_id INT, account_id INT, date_yymmdd VARCHAR(6), trans_type VARCHAR(10),
                          operation VARCHAR(20), amount DECIMAL(12,2), balance DECIMAL(12,2),
                          k_symbol VARCHAR(15), bank VARCHAR(2), partner_account VARCHAR(10));

LOAD DATA LOCAL INFILE 'data/account.asc' INTO TABLE stg_account FIELDS TERMINATED BY ';' OPTIONALLY ENCLOSED BY '"' LINES TERMINATED BY '\n' IGNORE 1 LINES;
LOAD DATA LOCAL INFILE 'data/client.asc'  INTO TABLE stg_client  FIELDS TERMINATED BY ';' OPTIONALLY ENCLOSED BY '"' LINES TERMINATED BY '\n' IGNORE 1 LINES;
LOAD DATA LOCAL INFILE 'data/disp.asc'    INTO TABLE stg_disp    FIELDS TERMINATED BY ';' OPTIONALLY ENCLOSED BY '"' LINES TERMINATED BY '\n' IGNORE 1 LINES;
LOAD DATA LOCAL INFILE 'data/card.asc'    INTO TABLE stg_card    FIELDS TERMINATED BY ';' OPTIONALLY ENCLOSED BY '"' LINES TERMINATED BY '\n' IGNORE 1 LINES;
LOAD DATA LOCAL INFILE 'data/loan.asc'    INTO TABLE stg_loan    FIELDS TERMINATED BY ';' OPTIONALLY ENCLOSED BY '"' LINES TERMINATED BY '\n' IGNORE 1 LINES;
LOAD DATA LOCAL INFILE 'data/order.asc'   INTO TABLE stg_order   FIELDS TERMINATED BY ';' OPTIONALLY ENCLOSED BY '"' LINES TERMINATED BY '\n' IGNORE 1 LINES;
LOAD DATA LOCAL INFILE 'data/trans.asc'   INTO TABLE stg_trans   FIELDS TERMINATED BY ';' OPTIONALLY ENCLOSED BY '"' LINES TERMINATED BY '\n' IGNORE 1 LINES;

-- ---------------- Step 2: normalise into the OLTP ----------------
USE bank_oltp;
-- remove the sample rows of script 02 (reference tables are kept)
DELETE FROM bank_transaction;
DELETE FROM permanent_order;
DELETE FROM card;
DELETE FROM loan;
DELETE FROM disposition;
DELETE FROM account;
DELETE FROM client;

INSERT INTO client (client_id, birth_date, gender, district_id)
SELECT s.client_id,
       CAST(CONCAT('19', SUBSTRING(s.birth_number, 1, 2), '-',
                   CASE SUBSTRING(s.birth_number, 3, 1)               -- women: month + 50
                        WHEN '5' THEN CONCAT('0', SUBSTRING(s.birth_number, 4, 1))
                        WHEN '6' THEN CONCAT('1', SUBSTRING(s.birth_number, 4, 1))
                        ELSE SUBSTRING(s.birth_number, 3, 2) END, '-',
                   SUBSTRING(s.birth_number, 5, 2)) AS DATE),
       CASE WHEN SUBSTRING(s.birth_number, 3, 1) IN ('5', '6') THEN 'F' ELSE 'M' END,
       s.district_id
FROM bank_staging.stg_client s;

INSERT INTO account (account_id, district_id, frequency_id, open_date)
SELECT s.account_id, s.district_id, f.frequency_id,
       CAST(CONCAT('19', SUBSTRING(s.date_yymmdd, 1, 2), '-', SUBSTRING(s.date_yymmdd, 3, 2), '-', SUBSTRING(s.date_yymmdd, 5, 2)) AS DATE)
FROM bank_staging.stg_account s
JOIN statement_frequency f ON f.frequency_code = s.frequency;

INSERT INTO disposition (disp_id, client_id, account_id, disp_type)
SELECT disp_id, client_id, account_id, disp_type FROM bank_staging.stg_disp;

INSERT INTO card (card_id, disp_id, card_type_id, issued_date)
SELECT s.card_id, s.disp_id, ct.card_type_id,
       CAST(CONCAT('19', SUBSTRING(s.issued, 1, 2), '-', SUBSTRING(s.issued, 3, 2), '-', SUBSTRING(s.issued, 5, 2)) AS DATE)
FROM bank_staging.stg_card s
JOIN card_type ct ON ct.card_type_name = s.card_type;

-- loan.payments is not stored: it always equals amount / duration (3NF)
INSERT INTO loan (loan_id, account_id, loan_date, amount, duration_months, status_code)
SELECT s.loan_id, s.account_id,
       CAST(CONCAT('19', SUBSTRING(s.date_yymmdd, 1, 2), '-', SUBSTRING(s.date_yymmdd, 3, 2), '-', SUBSTRING(s.date_yymmdd, 5, 2)) AS DATE),
       s.amount, s.duration, s.status
FROM bank_staging.stg_loan s;

INSERT INTO permanent_order (order_id, account_id, bank_to, account_to, amount, purpose_id)
SELECT s.order_id, s.account_id, s.bank_to, s.account_to, s.amount, p.purpose_id
FROM bank_staging.stg_order s
LEFT JOIN payment_purpose p ON p.purpose_code = NULLIF(TRIM(s.k_symbol), '');

INSERT INTO bank_transaction (trans_id, account_id, trans_date, trans_type_id, operation_id, amount, balance_after,
                              purpose_id, partner_bank, partner_account)
SELECT s.trans_id, s.account_id,
       CAST(CONCAT('19', SUBSTRING(s.date_yymmdd, 1, 2), '-', SUBSTRING(s.date_yymmdd, 3, 2), '-', SUBSTRING(s.date_yymmdd, 5, 2)) AS DATE),
       tt.trans_type_id, o.operation_id, s.amount, s.balance, p.purpose_id,
       NULLIF(TRIM(s.bank), ''), NULLIF(TRIM(s.partner_account), '')
FROM bank_staging.stg_trans s
JOIN transaction_type tt          ON tt.trans_type_code = s.trans_type
LEFT JOIN transaction_operation o ON o.operation_code = NULLIF(TRIM(s.operation), '')
LEFT JOIN payment_purpose p       ON p.purpose_code = NULLIF(TRIM(s.k_symbol), '');

-- ---------------- reconciliation: row counts must match the source files ----------------
SELECT 'client' AS tbl, COUNT(*) AS n_rows FROM client           -- expected 5369
UNION ALL SELECT 'account', COUNT(*) FROM account                -- 4500
UNION ALL SELECT 'disposition', COUNT(*) FROM disposition        -- 5369
UNION ALL SELECT 'card', COUNT(*) FROM card                      -- 892
UNION ALL SELECT 'loan', COUNT(*) FROM loan                      -- 682
UNION ALL SELECT 'permanent_order', COUNT(*) FROM permanent_order -- 6471
UNION ALL SELECT 'bank_transaction', COUNT(*) FROM bank_transaction; -- 1056320
