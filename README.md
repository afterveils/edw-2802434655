# Data Warehouse Architecture & Analytics: Berka Bank

Final term project for **ISYS6932003 Enterprise Data Warehouse** (School of Information Systems, Business Analytics, BINUS University, 2026/2027 Odd).
Kingbert Novrian Suwono, 2802434655.

The project builds an end-to-end data warehouse for a retail bank (case 3, Digital Banking Services) from the real, anonymised records of a Czech bank, 1993 to 1998. It goes from the bank's raw files to a 3NF operational database, an ETL process, a star schema (fact constellation), two OLAP cubes, an Excel BI prototype and an interactive HTML dashboard.

**Live dashboard:** https://afterveils.github.io/edw-2802434655/dashboard/Berka_Bank_Dashboard.html

## Repository contents

| Path | Contents |
|---|---|
| `Technical_Documentation_Report.pdf` | Technical report: Tasks 1 to 5, recommendations, AI use declaration |
| `Technical_Documentation_Report.docx` | Editable Word version of the report |
| `sql/01_OLTP_DDL_Berka.sql` | OLTP database `bank_oltp`: 16 tables in 3NF with PK, FK, UNIQUE and CHECK constraints |
| `sql/02_OLTP_Insert_Reference_and_Sample.sql` | Code lists, all 77 districts with 1995/1996 statistics, and a sample of real records |
| `sql/03_OLTP_Load_Full_Berka.sql` | Loads the 8 raw files through staging tables (`bank_staging`) into `bank_oltp` |
| `sql/04_OLAP_DDL_Star_Schema.sql` | Data warehouse `bank_dw`: 7 dimensions and 2 fact tables |
| `sql/05_ETL_Load_Data_Warehouse.sql` | ETL from `bank_oltp` to `bank_dw`: surrogate keys, junk dimension, SCD Type 2 client, fact loads, reconciliation |
| `sql/06_OLAP_Cubes_and_Queries.sql` | Cube views and roll-up, slice, dice, drill-down and pivot queries |
| `diagrams/` | OLTP ERD (3NF) and data warehouse star schema, as PNG and PDF |
| `data/` | The 8 raw source files of the bank (`.asc`), unchanged |
| `Berka_Bank_BI_Prototype.xlsx` | Excel BI prototype: both cube datasets, 7 pivot tables and a KPI dashboard |
| `dashboard/Berka_Bank_Dashboard.html` | Interactive dashboard in one self-contained HTML file |

## Dataset

The project uses the **PKDD'99 Financial dataset**, also known as the Berka dataset. Petr Berka and Marta Sochorová prepared it for the PKDD'99 Discovery Challenge from the real, anonymised data of a Czech bank. It covers clients, accounts, transactions, standing orders, loans and cards from January 1993 to December 1998, plus demographic data for the bank's 77 districts. Amounts are in Czech koruna (CZK).

The challenge states the bank's problem this way: managers have only a vague idea of who is a good client, to whom more services can be offered, and who is a bad client, who must be watched to limit losses. Of the 682 loans, 606 were repaid or are running without problems and 76 are bad.

### Links

- CTU Prague Relational Learning Repository, dataset page: https://relational.fel.cvut.cz/dataset/Financial
- Original PKDD'99 challenge page (web archive): https://web.archive.org/web/20180506061559/http://lisp.vse.cz/pkdd99/Challenge/chall.htm
- The CTU repository also serves the data from a public MariaDB server (host `relational.fel.cvut.cz`, port `3306`, user `guest`, password `ctu-relational`, database `financial`), as given on its dataset page.

### Raw files in this repository

The files are semicolon-separated text with a header row and quoted strings, exactly as the bank delivered them. Dates are written as `YYMMDD`. Codes and descriptions are in Czech.

| File | Rows | Description | Raw link |
|---|---:|---|---|
| `account.asc` | 4,500 | One row per account: branch district, statement frequency, opening date | [raw](https://raw.githubusercontent.com/afterveils/edw-2802434655/main/data/account.asc) |
| `client.asc` | 5,369 | One row per client: birth number (encodes birth date and gender: women have 50 added to the month) and home district | [raw](https://raw.githubusercontent.com/afterveils/edw-2802434655/main/data/client.asc) |
| `disp.asc` | 5,369 | Dispositions linking clients to accounts, with the right type (`OWNER` or `DISPONENT`) | [raw](https://raw.githubusercontent.com/afterveils/edw-2802434655/main/data/disp.asc) |
| `order.asc` | 6,471 | Standing (permanent) payment orders: recipient bank and account, amount, purpose code | [raw](https://raw.githubusercontent.com/afterveils/edw-2802434655/main/data/order.asc) |
| `trans.asc` | 1,056,320 | Every transaction on every account: date, type (`PRIJEM` credit, `VYDAJ` debit), operation, amount, balance after the posting, purpose code, partner bank and account | [raw](https://raw.githubusercontent.com/afterveils/edw-2802434655/main/data/trans.asc) |
| `loan.asc` | 682 | One row per loan: date granted, amount, duration in months, monthly payment, status (`A` finished OK, `B` finished not paid, `C` running OK, `D` running, client in debt) | [raw](https://raw.githubusercontent.com/afterveils/edw-2802434655/main/data/loan.asc) |
| `card.asc` | 892 | Credit cards issued to a disposition: type (`junior`, `classic`, `gold`) and issue date | [raw](https://raw.githubusercontent.com/afterveils/edw-2802434655/main/data/card.asc) |
| `district.asc` | 77 | Demographics per district (columns `A1` to `A16`): region, inhabitants, municipalities, urban ratio, average salary, unemployment and crime for 1995 and 1996, entrepreneurs per 1,000 | [raw](https://raw.githubusercontent.com/afterveils/edw-2802434655/main/data/district.asc) |

`trans.asc` is about 68 MB. The raw links work for anyone only if this repository is public. A `.gitattributes` rule keeps the `.asc` files byte for byte (LF line endings), so Git on Windows does not convert them; script 03 expects `\n` line ends.

## How to run

### Requirements

- MySQL 8.0 (InnoDB)
- `local_infile` enabled on the server, and the MySQL client started with `--local-infile=1` (script 03 reads the raw files with `LOAD DATA LOCAL INFILE`)
- Script 03 opens the files by the relative path `data/...`, so start the client from the repository root

### Steps

1. Clone the repository and open a terminal in its root folder:

   ```bash
   git clone https://github.com/afterveils/edw-2802434655.git
   cd edw-2802434655
   ```

2. Allow local file loading on the server (once, as an admin user):

   ```sql
   SET GLOBAL local_infile = 1;
   ```

3. Start the client from the repository root with local loading enabled:

   ```bash
   mysql --local-infile=1 -u root -p
   ```

4. Run the scripts in order:

   ```sql
   SOURCE sql/01_OLTP_DDL_Berka.sql;
   SOURCE sql/02_OLTP_Insert_Reference_and_Sample.sql;
   SOURCE sql/03_OLTP_Load_Full_Berka.sql;
   SOURCE sql/04_OLAP_DDL_Star_Schema.sql;
   SOURCE sql/05_ETL_Load_Data_Warehouse.sql;
   SOURCE sql/06_OLAP_Cubes_and_Queries.sql;
   ```

   | Script | Creates or fills |
   |---|---|
   | 01 | Database `bank_oltp` (drops it first if it exists) |
   | 02 | Reference data and a small sample in `bank_oltp`. Stopping here gives the sample OLTP only |
   | 03 | Database `bank_staging`, then the full dataset in `bank_oltp` (replaces the sample) |
   | 04 | Database `bank_dw` (drops it first if it exists) |
   | 05 | Dimensions and facts in `bank_dw`, then reconciliation checks |
   | 06 | Cube views and the OLAP example queries Q1 to Q5 |

5. Check the load. After a full run the row counts match the source files:

   | Table | Rows |
   |---|---:|
   | `bank_oltp.client` | 5,369 |
   | `bank_oltp.account` | 4,500 |
   | `bank_oltp.disposition` | 5,369 |
   | `bank_oltp.card` | 892 |
   | `bank_oltp.loan` | 682 |
   | `bank_oltp.permanent_order` | 6,471 |
   | `bank_oltp.bank_transaction` | 1,056,320 |
   | `bank_dw.fact_transaction` | 1,056,320 |
   | `bank_dw.fact_loan` | 682 |

### BI prototype and dashboard

- **Excel:** open `Berka_Bank_BI_Prototype.xlsx`. The `Dashboard` sheet has the KPIs and charts; the `PT1_*` and `PT2_*` sheets hold the 7 pivot tables, with filter fields for slicing and dicing. After editing `Cube1_Data` or `Cube2_Data`, right-click a pivot and choose Refresh.
- **HTML:** open the [live dashboard on GitHub Pages](https://afterveils.github.io/edw-2802434655/dashboard/Berka_Bank_Dashboard.html), or open `dashboard/Berka_Bank_Dashboard.html` locally in any modern browser. It needs no server or internet connection: the aggregated cube data is embedded in the file. It has year and region filters, a tab per cube, hover tooltips, a table view for every chart, drill-down from region to district on negative-balance postings, and light and dark modes.

## Data warehouse design

- **Facts:** `fact_transaction` (one posted transaction on one account on one day, 1,056,320 rows) and `fact_loan` (one loan at its grant date with its current status, 682 rows).
- **Dimensions:** `dim_date`, `dim_district`, `dim_client` (SCD Type 2), `dim_account`, `dim_trans_profile` (junk dimension), `dim_loan_status` and `dim_loan_term`. The first four are conformed, so the two stars form a fact constellation.
- **Cubes:** Cube 1, Transaction Activity, for Retail Banking Operations; Cube 2, Credit Risk, for Credit Risk and Loan Approval.

## Main findings

- Transactions grew 3.5x from 1994 to 1998, but cash deposits and withdrawals still carry 74.6% of all value.
- January cash withdrawals are 5.2x February's, and the pattern repeats every year.
- Postings that left an account below zero rose 5.3x from 1996 to 1998, while all transactions grew 1.64x.
- 11.1% of loans are bad, but they hold 15.1% of the amount lent.
- All 27 loans granted to accounts that had already gone below zero became bad.

The report explains each finding and the six recommendations that follow from them.

## References

- Berka, P., & Sochorová, M. (1999). *PKDD'99 Discovery Challenge: Guide to the financial data set.* University of Economics, Prague.
- Motl, J., & Schulte, O. (2015). *The CTU Prague Relational Learning Repository.* arXiv:1511.03086.
- Kimball, R., & Ross, M. (2013). *The Data Warehouse Toolkit: The Definitive Guide to Dimensional Modeling* (3rd ed.). Wiley.

AI use for this project is declared in the last page of the report.
