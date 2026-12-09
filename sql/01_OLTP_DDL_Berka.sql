-- =============================================================
-- OLTP operational database (3NF) for the PKDD'99 Financial (Berka) dataset
-- Author : Kingbert Novrian Suwono (2802434655) | ISYS6932003 Enterprise Data Warehouse
-- Source: real anonymised data of a Czech bank, 1993-1998 (Berka & Sochorova, PKDD'99 Discovery Challenge)
-- Target DBMS : MySQL 8.0 (InnoDB)
-- Normalisation changes vs. the raw files:
--   * birth_number split into birth_date + gender          (1NF: atomic values)
--   * Czech code strings moved to lookup tables             (3NF: no repeated descriptive text)
--   * region moved out of district                          (3NF: district -> region)
--   * '95/'96 unemployment & crime columns -> one row/year  (no repeating column groups)
--   * loan.payments dropped: payments = amount / duration   (3NF: no derived non-key attribute)
-- =============================================================
DROP DATABASE IF EXISTS bank_oltp;
CREATE DATABASE bank_oltp;
USE bank_oltp;

-- ---------- Geography / demographics ----------
CREATE TABLE region (
    region_id    INT          NOT NULL,
    region_name  VARCHAR(30)  NOT NULL,
    CONSTRAINT pk_region PRIMARY KEY (region_id),
    CONSTRAINT uq_region_name UNIQUE (region_name)
) ENGINE=InnoDB;

CREATE TABLE district (
    district_id               INT           NOT NULL,   -- A1
    district_name             VARCHAR(40)   NOT NULL,   -- A2
    region_id                 INT           NOT NULL,   -- A3
    inhabitants               INT           NOT NULL,   -- A4
    municipalities_lt_500     INT           NOT NULL,   -- A5
    municipalities_500_1999   INT           NOT NULL,   -- A6
    municipalities_2000_9999  INT           NOT NULL,   -- A7
    municipalities_ge_10000   INT           NOT NULL,   -- A8
    city_count                INT           NOT NULL,   -- A9
    urban_ratio_pct           DECIMAL(5,1)  NOT NULL,   -- A10
    average_salary            INT           NOT NULL,   -- A11 (CZK)
    entrepreneurs_per_1000    INT           NOT NULL,   -- A14
    CONSTRAINT pk_district PRIMARY KEY (district_id),
    CONSTRAINT fk_district_region FOREIGN KEY (region_id) REFERENCES region (region_id)
) ENGINE=InnoDB;

CREATE TABLE district_annual_stat (                      -- A12/A13 and A15/A16, one row per year
    district_id        INT           NOT NULL,
    stat_year          SMALLINT      NOT NULL,
    unemployment_rate  DECIMAL(5,2)  NULL,               -- some 1995 values are missing in the source
    crimes_committed   INT           NULL,
    CONSTRAINT pk_district_annual_stat PRIMARY KEY (district_id, stat_year),
    CONSTRAINT fk_das_district FOREIGN KEY (district_id) REFERENCES district (district_id)
) ENGINE=InnoDB;

-- ---------- Clients and accounts ----------
CREATE TABLE client (
    client_id    INT      NOT NULL,
    birth_date   DATE     NOT NULL,                     -- decoded from birth_number
    gender       CHAR(1)  NOT NULL,                     -- birth_number month + 50 = female
    district_id  INT      NOT NULL,                     -- client's address
    CONSTRAINT pk_client PRIMARY KEY (client_id),
    CONSTRAINT ck_client_gender CHECK (gender IN ('M','F')),
    CONSTRAINT fk_client_district FOREIGN KEY (district_id) REFERENCES district (district_id)
) ENGINE=InnoDB;

CREATE TABLE statement_frequency (
    frequency_id    INT          NOT NULL,
    frequency_code  VARCHAR(20)  NOT NULL,              -- original Czech code
    frequency_desc  VARCHAR(40)  NOT NULL,
    CONSTRAINT pk_statement_frequency PRIMARY KEY (frequency_id),
    CONSTRAINT uq_frequency_code UNIQUE (frequency_code)
) ENGINE=InnoDB;

CREATE TABLE account (
    account_id    INT   NOT NULL,
    district_id   INT   NOT NULL,                       -- branch location
    frequency_id  INT   NOT NULL,
    open_date     DATE  NOT NULL,
    CONSTRAINT pk_account PRIMARY KEY (account_id),
    CONSTRAINT fk_account_district FOREIGN KEY (district_id) REFERENCES district (district_id),
    CONSTRAINT fk_account_frequency FOREIGN KEY (frequency_id) REFERENCES statement_frequency (frequency_id)
) ENGINE=InnoDB;

CREATE TABLE disposition (                               -- resolves client M:N account
    disp_id     INT          NOT NULL,
    client_id   INT          NOT NULL,
    account_id  INT          NOT NULL,
    disp_type   VARCHAR(10)  NOT NULL,                  -- only OWNER may order payments / ask for a loan
    CONSTRAINT pk_disposition PRIMARY KEY (disp_id),
    CONSTRAINT uq_disposition UNIQUE (client_id, account_id),
    CONSTRAINT ck_disp_type CHECK (disp_type IN ('OWNER','DISPONENT')),
    CONSTRAINT fk_disp_client FOREIGN KEY (client_id) REFERENCES client (client_id),
    CONSTRAINT fk_disp_account FOREIGN KEY (account_id) REFERENCES account (account_id)
) ENGINE=InnoDB;

-- ---------- Cards ----------
CREATE TABLE card_type (
    card_type_id    INT          NOT NULL,
    card_type_name  VARCHAR(10)  NOT NULL,              -- junior / classic / gold
    CONSTRAINT pk_card_type PRIMARY KEY (card_type_id),
    CONSTRAINT uq_card_type_name UNIQUE (card_type_name)
) ENGINE=InnoDB;

CREATE TABLE card (
    card_id       INT   NOT NULL,
    disp_id       INT   NOT NULL,
    card_type_id  INT   NOT NULL,
    issued_date   DATE  NOT NULL,
    CONSTRAINT pk_card PRIMARY KEY (card_id),
    CONSTRAINT fk_card_disp FOREIGN KEY (disp_id) REFERENCES disposition (disp_id),
    CONSTRAINT fk_card_type FOREIGN KEY (card_type_id) REFERENCES card_type (card_type_id)
) ENGINE=InnoDB;

-- ---------- Loans ----------
CREATE TABLE loan_status (
    status_code   CHAR(1)      NOT NULL,                -- A, B, C, D
    status_desc   VARCHAR(50)  NOT NULL,
    is_finished   TINYINT      NOT NULL,
    is_problem    TINYINT      NOT NULL,                -- B and D = bad loans
    CONSTRAINT pk_loan_status PRIMARY KEY (status_code)
) ENGINE=InnoDB;

CREATE TABLE loan (
    loan_id          INT            NOT NULL,
    account_id       INT            NOT NULL,
    loan_date        DATE           NOT NULL,
    amount           DECIMAL(12,2)  NOT NULL,
    duration_months  SMALLINT       NOT NULL,
    status_code      CHAR(1)        NOT NULL,
    CONSTRAINT pk_loan PRIMARY KEY (loan_id),
    CONSTRAINT uq_loan_account UNIQUE (account_id),     -- at most one loan per account
    CONSTRAINT fk_loan_account FOREIGN KEY (account_id) REFERENCES account (account_id),
    CONSTRAINT fk_loan_status FOREIGN KEY (status_code) REFERENCES loan_status (status_code)
) ENGINE=InnoDB;

-- ---------- Payments and transactions ----------
CREATE TABLE payment_purpose (                           -- k_symbol
    purpose_id    INT          NOT NULL,
    purpose_code  VARCHAR(15)  NOT NULL,                -- original Czech code
    purpose_desc  VARCHAR(40)  NOT NULL,
    CONSTRAINT pk_payment_purpose PRIMARY KEY (purpose_id),
    CONSTRAINT uq_purpose_code UNIQUE (purpose_code)
) ENGINE=InnoDB;

CREATE TABLE permanent_order (
    order_id     INT            NOT NULL,
    account_id   INT            NOT NULL,
    bank_to      CHAR(2)        NOT NULL,               -- recipient bank code
    account_to   VARCHAR(10)    NOT NULL,
    amount       DECIMAL(12,2)  NOT NULL,
    purpose_id   INT            NULL,
    CONSTRAINT pk_permanent_order PRIMARY KEY (order_id),
    CONSTRAINT fk_order_account FOREIGN KEY (account_id) REFERENCES account (account_id),
    CONSTRAINT fk_order_purpose FOREIGN KEY (purpose_id) REFERENCES payment_purpose (purpose_id)
) ENGINE=InnoDB;

CREATE TABLE transaction_type (
    trans_type_id    INT          NOT NULL,
    trans_type_code  VARCHAR(10)  NOT NULL,             -- PRIJEM / VYDAJ / VYBER (source quirk)
    trans_type_desc  VARCHAR(40)  NOT NULL,
    direction        CHAR(2)      NOT NULL,             -- CR = money in, DR = money out
    CONSTRAINT pk_transaction_type PRIMARY KEY (trans_type_id),
    CONSTRAINT uq_trans_type_code UNIQUE (trans_type_code),
    CONSTRAINT ck_trans_direction CHECK (direction IN ('CR','DR'))
) ENGINE=InnoDB;

CREATE TABLE transaction_operation (
    operation_id    INT          NOT NULL,
    operation_code  VARCHAR(20)  NOT NULL,              -- original Czech code
    operation_desc  VARCHAR(40)  NOT NULL,
    CONSTRAINT pk_transaction_operation PRIMARY KEY (operation_id),
    CONSTRAINT uq_operation_code UNIQUE (operation_code)
) ENGINE=InnoDB;

CREATE TABLE bank_transaction (
    trans_id          INT            NOT NULL,
    account_id        INT            NOT NULL,
    trans_date        DATE           NOT NULL,
    trans_type_id     INT            NOT NULL,
    operation_id      INT            NULL,              -- NULL for e.g. interest credited
    amount            DECIMAL(12,2)  NOT NULL,
    balance_after     DECIMAL(12,2)  NOT NULL,          -- ledger balance at posting (audit value)
    purpose_id        INT            NULL,
    partner_bank      CHAR(2)        NULL,
    partner_account   VARCHAR(10)    NULL,
    CONSTRAINT pk_bank_transaction PRIMARY KEY (trans_id),
    CONSTRAINT fk_trans_account FOREIGN KEY (account_id) REFERENCES account (account_id),
    CONSTRAINT fk_trans_type FOREIGN KEY (trans_type_id) REFERENCES transaction_type (trans_type_id),
    CONSTRAINT fk_trans_operation FOREIGN KEY (operation_id) REFERENCES transaction_operation (operation_id),
    CONSTRAINT fk_trans_purpose FOREIGN KEY (purpose_id) REFERENCES payment_purpose (purpose_id)
) ENGINE=InnoDB;

CREATE INDEX ix_trans_account_date ON bank_transaction (account_id, trans_date);
