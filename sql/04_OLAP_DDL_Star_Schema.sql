-- =============================================================
-- Author : Kingbert Novrian Suwono (2802434655) | ISYS6932003 Enterprise Data Warehouse
-- Data warehouse (OLAP) for the PKDD'99 Financial (Berka) bank - fact constellation
--   fact_transaction : grain = one posted transaction on one account (transaction fact)
--   fact_loan        : grain = one loan at the date it was granted (one row per loan)
-- Surrogate keys (*_key) are AUTO_INCREMENT integers; *_id columns keep the OLTP natural key.
-- dim_date, dim_client, dim_account and dim_district are conformed (shared by both facts).
-- Target DBMS : MySQL 8.0 (InnoDB)
-- =============================================================
DROP DATABASE IF EXISTS bank_dw;
CREATE DATABASE bank_dw;
USE bank_dw;

-- ======================= DIMENSIONS =======================
CREATE TABLE dim_date (
    date_key          INT          NOT NULL,          -- smart key YYYYMMDD
    full_date         DATE         NOT NULL,
    day_of_month      TINYINT      NOT NULL,
    day_name          VARCHAR(10)  NOT NULL,
    day_of_week       TINYINT      NOT NULL,          -- 1 = Monday
    is_weekend        TINYINT      NOT NULL,
    is_month_end      TINYINT      NOT NULL,
    month_no          TINYINT      NOT NULL,
    month_name        VARCHAR(10)  NOT NULL,
    year_month_label  CHAR(7)      NOT NULL,          -- e.g. 1997-03
    quarter_no        TINYINT      NOT NULL,
    quarter_label     CHAR(7)      NOT NULL,          -- e.g. 1997-Q1
    year_no           SMALLINT     NOT NULL,
    CONSTRAINT pk_dim_date PRIMARY KEY (date_key),
    CONSTRAINT uq_dim_date UNIQUE (full_date)
) ENGINE=InnoDB;

CREATE TABLE dim_district (                          -- role-playing: branch district / client home district
    district_key            INT           NOT NULL AUTO_INCREMENT,
    district_id             INT           NOT NULL,
    district_name           VARCHAR(40)   NOT NULL,
    region_name             VARCHAR(30)   NOT NULL,   -- hierarchy: region > district
    inhabitants             INT           NOT NULL,
    urban_ratio_pct         DECIMAL(5,1)  NOT NULL,
    average_salary          INT           NOT NULL,
    salary_band             VARCHAR(10)   NOT NULL,   -- Low / Medium / High
    unemployment_rate_1996  DECIMAL(5,2)  NOT NULL,
    unemployment_band       VARCHAR(10)   NOT NULL,   -- Low / Medium / High
    entrepreneurs_per_1000  INT           NOT NULL,
    CONSTRAINT pk_dim_district PRIMARY KEY (district_key),
    CONSTRAINT uq_dim_district_nk UNIQUE (district_id)
) ENGINE=InnoDB;

CREATE TABLE dim_client (                            -- account owner; SCD Type 2 ready
    client_key          INT           NOT NULL AUTO_INCREMENT,
    client_id           INT           NOT NULL,
    gender              CHAR(1)       NOT NULL,
    birth_year          SMALLINT      NOT NULL,
    age_group           VARCHAR(10)   NOT NULL,       -- age on 1999-01-01 (end of data)
    home_district_name  VARCHAR(40)   NOT NULL,       -- tracked (Type 2)
    home_region_name    VARCHAR(30)   NOT NULL,       -- tracked (Type 2)
    effective_date      DATE          NOT NULL,
    expiry_date         DATE          NOT NULL,
    is_current          TINYINT       NOT NULL,
    CONSTRAINT pk_dim_client PRIMARY KEY (client_key)
) ENGINE=InnoDB;
CREATE INDEX ix_dim_client_nk ON dim_client (client_id, effective_date, expiry_date);

CREATE TABLE dim_account (
    account_key          INT          NOT NULL AUTO_INCREMENT,
    account_id           INT          NOT NULL,
    statement_frequency  VARCHAR(40)  NOT NULL,
    open_date            DATE         NOT NULL,
    open_year            SMALLINT     NOT NULL,
    card_held            VARCHAR(10)  NOT NULL,       -- best card on the account: gold/classic/junior/none
    user_count           TINYINT      NOT NULL,       -- 1 = owner only, 2 = owner + disponent
    CONSTRAINT pk_dim_account PRIMARY KEY (account_key),
    CONSTRAINT uq_dim_account_nk UNIQUE (account_id)
) ENGINE=InnoDB;

CREATE TABLE dim_trans_profile (                     -- junk dimension: type x operation x purpose
    trans_profile_key  INT          NOT NULL AUTO_INCREMENT,
    trans_type_code    VARCHAR(10)  NOT NULL,
    operation_code     VARCHAR(20)  NOT NULL,         -- '(none)' when empty in source
    purpose_code       VARCHAR(15)  NOT NULL,         -- '(none)' when empty in source
    direction          VARCHAR(10)  NOT NULL,         -- Inflow / Outflow
    txn_category       VARCHAR(30)  NOT NULL,         -- business name, e.g. Cash withdrawal
    channel            VARCHAR(15)  NOT NULL,         -- Branch cash / Card / Bank transfer / Bank posting
    CONSTRAINT pk_dim_trans_profile PRIMARY KEY (trans_profile_key),
    CONSTRAINT uq_dim_trans_profile UNIQUE (trans_type_code, operation_code, purpose_code)
) ENGINE=InnoDB;

CREATE TABLE dim_loan_status (
    loan_status_key  INT          NOT NULL AUTO_INCREMENT,
    status_code      CHAR(1)      NOT NULL,
    status_desc      VARCHAR(50)  NOT NULL,
    loan_quality     VARCHAR(5)   NOT NULL,           -- Good (A, C) / Bad (B, D)
    contract_state   VARCHAR(10)  NOT NULL,           -- Finished (A, B) / Running (C, D)
    CONSTRAINT pk_dim_loan_status PRIMARY KEY (loan_status_key),
    CONSTRAINT uq_dim_loan_status UNIQUE (status_code)
) ENGINE=InnoDB;

CREATE TABLE dim_loan_term (
    loan_term_key    INT          NOT NULL AUTO_INCREMENT,
    duration_months  SMALLINT     NOT NULL,
    term_label       VARCHAR(12)  NOT NULL,           -- e.g. 24 months
    term_band        VARCHAR(20)  NOT NULL,           -- Short (12-24) / Medium (36) / Long (48-60)
    CONSTRAINT pk_dim_loan_term PRIMARY KEY (loan_term_key),
    CONSTRAINT uq_dim_loan_term UNIQUE (duration_months)
) ENGINE=InnoDB;

-- ======================= FACTS =======================
CREATE TABLE fact_transaction (
    transaction_key       BIGINT         NOT NULL AUTO_INCREMENT,
    date_key              INT            NOT NULL,
    account_key           INT            NOT NULL,
    client_key            INT            NOT NULL,    -- account owner
    branch_district_key   INT            NOT NULL,    -- role: branch of the account
    trans_profile_key     INT            NOT NULL,
    trans_id              INT            NOT NULL,    -- degenerate dimension
    amount                DECIMAL(12,2)  NOT NULL,    -- additive
    signed_amount         DECIMAL(12,2)  NOT NULL,    -- additive: +inflow / -outflow (net flow)
    transaction_count     TINYINT        NOT NULL,    -- additive (always 1)
    balance_after         DECIMAL(12,2)  NOT NULL,    -- semi-additive (not across time)
    negative_balance_flag TINYINT        NOT NULL,    -- additive count of postings that left the balance < 0
    CONSTRAINT pk_fact_transaction PRIMARY KEY (transaction_key),
    CONSTRAINT fk_ft_date     FOREIGN KEY (date_key)            REFERENCES dim_date (date_key),
    CONSTRAINT fk_ft_account  FOREIGN KEY (account_key)         REFERENCES dim_account (account_key),
    CONSTRAINT fk_ft_client   FOREIGN KEY (client_key)          REFERENCES dim_client (client_key),
    CONSTRAINT fk_ft_district FOREIGN KEY (branch_district_key) REFERENCES dim_district (district_key),
    CONSTRAINT fk_ft_profile  FOREIGN KEY (trans_profile_key)   REFERENCES dim_trans_profile (trans_profile_key)
) ENGINE=InnoDB;

CREATE TABLE fact_loan (
    loan_key                    INT            NOT NULL AUTO_INCREMENT,
    loan_date_key               INT            NOT NULL,
    account_key                 INT            NOT NULL,
    client_key                  INT            NOT NULL,    -- account owner = borrower
    branch_district_key         INT            NOT NULL,
    loan_status_key             INT            NOT NULL,
    loan_term_key               INT            NOT NULL,
    loan_id                     INT            NOT NULL,    -- degenerate dimension
    loan_amount                 DECIMAL(12,2)  NOT NULL,    -- additive
    monthly_payment             DECIMAL(12,2)  NOT NULL,    -- additive across loans (amount / duration)
    loan_count                  TINYINT        NOT NULL,    -- additive (always 1)
    bad_loan_count              TINYINT        NOT NULL,    -- additive (1 if status B or D)
    avg_balance_before          DECIMAL(12,2)  NOT NULL,    -- non-additive: mean balance before the loan date
    min_balance_before          DECIMAL(12,2)  NOT NULL,    -- non-additive: lowest balance before the loan date
    negative_balance_events     INT            NOT NULL,    -- additive: postings with balance < 0 before the loan
    months_history_before       SMALLINT       NOT NULL,    -- non-additive: account age at loan date (months)
    CONSTRAINT pk_fact_loan PRIMARY KEY (loan_key),
    CONSTRAINT uq_fact_loan UNIQUE (loan_id),
    CONSTRAINT fk_fl_date     FOREIGN KEY (loan_date_key)       REFERENCES dim_date (date_key),
    CONSTRAINT fk_fl_account  FOREIGN KEY (account_key)         REFERENCES dim_account (account_key),
    CONSTRAINT fk_fl_client   FOREIGN KEY (client_key)          REFERENCES dim_client (client_key),
    CONSTRAINT fk_fl_district FOREIGN KEY (branch_district_key) REFERENCES dim_district (district_key),
    CONSTRAINT fk_fl_status   FOREIGN KEY (loan_status_key)     REFERENCES dim_loan_status (loan_status_key),
    CONSTRAINT fk_fl_term     FOREIGN KEY (loan_term_key)       REFERENCES dim_loan_term (loan_term_key)
) ENGINE=InnoDB;
