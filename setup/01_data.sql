/* =====================================================================
   Xellia — CORTEX CODE BUILDATHON · Track B (Machine Learning)
   SYNTHETIC DATA  (repo file 01)  —  run AFTER 00_provision.sql
   ---------------------------------------------------------------------
   Creates database XELLIA_ML (RAW / ANALYTICS / APP) and an order-history
   dataset for demand forecasting:

     RAW.PRODUCTS           14     the anti-infective portfolio (API, finished
                                   dosage form, ready-to-use premix)
     RAW.CUSTOMER_ACCOUNTS  50k    who buys — contains contact PII
     RAW.ORDER_LINES        ~2.9M  36 complete months of order lines
     RAW.SUPPLY_EVENTS      ~40    documented production and supply events

   There is real, recoverable structure in the order history: every product
   and market has its own level, its own growth or decline, and its own
   seasonal shape. A few products also carry a supply disruption that
   suppressed demand for two or three months. None of the generating
   parameters are stored — the helper table that drives them is dropped at
   the end of this script.

   Planted quality issues (find them before you model): negative quantities,
   null product codes, product code case and whitespace drift, orphan
   account references, duplicate order lines, order dates in the future,
   impossible payment terms, account status encoding drift, and contact PII.

   All objects FULLY QUALIFIED. LARGE generation warehouse, dropped at the end.

   Synthetic data. Customer names, contacts and figures are invented.
   ===================================================================== */

USE ROLE ACCOUNTADMIN;   -- or your admin-like role

CREATE OR REPLACE WAREHOUSE XELLIA_GEN_WH
  WAREHOUSE_SIZE = 'LARGE' AUTO_SUSPEND = 60 AUTO_RESUME = TRUE INITIALLY_SUSPENDED = FALSE;
USE WAREHOUSE XELLIA_GEN_WH;
CREATE WAREHOUSE IF NOT EXISTS XELLIA_ML_WH
  WAREHOUSE_SIZE = 'MEDIUM' AUTO_SUSPEND = 60 AUTO_RESUME = TRUE INITIALLY_SUSPENDED = FALSE;

CREATE DATABASE IF NOT EXISTS XELLIA_ML;
CREATE SCHEMA IF NOT EXISTS XELLIA_ML.RAW;
CREATE SCHEMA IF NOT EXISTS XELLIA_ML.ANALYTICS;
CREATE SCHEMA IF NOT EXISTS XELLIA_ML.APP;

/* =====================================================================
   Hidden generating structure (dropped at the end of this script).
   Per product: demand level, order frequency, annual growth, seasonal
   amplitude and phase, an optional supply disruption window, the month it
   was first supplied, and whether demand is intermittent.
   ===================================================================== */
CREATE OR REPLACE TRANSIENT TABLE XELLIA_ML.RAW._GEN_PRODUCT_PARAMS (
  PRODUCT_CODE     STRING,
  PRODUCT_NAME     STRING,
  THERAPY_CLASS    STRING,
  PRODUCT_FORM     STRING,
  UNIT_OF_MEASURE  STRING,
  UNIT_PRICE_EUR   NUMBER(12,2),
  BASE_MONTHLY     NUMBER(12,2),   -- expected units per market per month
  ORDERS_TARGET    INT,            -- expected order lines per market per month
  GROWTH_YR        FLOAT,          -- fractional growth per year
  SEASON_AMP       FLOAT,          -- seasonal amplitude
  SEASON_PHASE     INT,            -- month offset of the seasonal peak
  DISRUPT_START    INT,            -- month index the disruption starts
  DISRUPT_LEN      INT,            -- months the disruption lasts (0 = none)
  LAUNCH_IDX       INT,            -- first month index with any demand
  INTERMITTENT     BOOLEAN         -- demand appears only in some months
);

INSERT INTO XELLIA_ML.RAW._GEN_PRODUCT_PARAMS VALUES
  ('VANCO-API','Vancomycin','Glycopeptide','API','kg',                          4200,   420,   30,  0.06, 0.18, 10, 14, 3, 0, FALSE),
  ('VANCO-FDF','Vancomycin Injection','Glycopeptide','Finished Dosage Form','vials', 46,  95000, 1950,  0.15, 0.22, 10,  0, 0, 0, FALSE),
  ('VANCO-RTU','Vancomycin Ready-to-Use Premix','Glycopeptide','Ready-to-Use Premix','vials', 78, 42000, 1350, 0.28, 0.20, 10, 0, 0, 8, FALSE),
  ('COLI-API','Colistimethate Sodium','Polymyxin','API','kg',                   7600,   180,   22, -0.04, 0.12,  9, 20, 2, 0, FALSE),
  ('COLI-FDF','Colistimethate Injection','Polymyxin','Finished Dosage Form','vials', 61, 61000, 1500, 0.05, 0.16, 9, 0, 0, 0, FALSE),
  ('POLYB-API','Polymyxin B','Polymyxin','API','kg',                            9100,    95,   14,  0.09, 0.10,  9,  0, 0, 0, FALSE),
  ('DAPTO-API','Daptomycin','Lipopeptide','API','kg',                           5400,   240,   26,  0.20, 0.08,  1,  0, 0, 0, FALSE),
  ('DAPTO-FDF','Daptomycin Injection','Lipopeptide','Finished Dosage Form','vials', 94, 78000, 1800, 0.22, 0.10, 1, 26, 2, 0, FALSE),
  ('TEICO-API','Teicoplanin','Glycopeptide','API','kg',                         6300,   130,   18, -0.12, 0.14, 10,  0, 0, 0, FALSE),
  ('BACI-API','Bacitracin','Polypeptide','API','kg',                            1800,   310,   24,  0.02, 0.20, 11,  0, 0, 0, FALSE),
  ('AMPHO-API','Amphotericin B','Polyene Antifungal','API','kg',               11500,    70,   12,  0.07, 0.26,  0,  8, 3, 0, FALSE),
  ('CASPO-FDF','Caspofungin Injection','Echinocandin','Finished Dosage Form','vials', 132, 34000, 1050, 0.18, 0.24, 0, 0, 0, 0, FALSE),
  ('TOBRA-FDF','Tobramycin Injection','Aminoglycoside','Finished Dosage Form','vials', 29, 52000, 1425, -0.06, 0.15, 10, 0, 0, 0, FALSE),
  ('NEOMY-API','Neomycin','Aminoglycoside','API','kg',                          1400,    45,    8,  0.03, 0.09,  6,  0, 0, 0, TRUE);

/* =====================================================================
   PRODUCTS (14) — the portfolio as the business sees it.
   Demand parameters are deliberately NOT exposed here.
   ===================================================================== */
CREATE OR REPLACE TABLE XELLIA_ML.RAW.PRODUCTS AS
SELECT
  PRODUCT_CODE,
  PRODUCT_NAME,
  THERAPY_CLASS,
  PRODUCT_FORM,
  UNIT_OF_MEASURE,
  UNIT_PRICE_EUR                                                                 AS LIST_PRICE_EUR,
  DATEADD('month', LAUNCH_IDX - 36, DATE_TRUNC('month', CURRENT_DATE()))         AS FIRST_SUPPLIED_MONTH
FROM XELLIA_ML.RAW._GEN_PRODUCT_PARAMS;

/* =====================================================================
   CUSTOMER_ACCOUNTS (50,000) — who buys. Contains contact PII.
   Accounts are blocked by market: 6,250 accounts per market, in the same
   market order used to generate demand, so market comes from this table.
   INCONSISTENCY: ~2% null contact names; ~3% impossible payment terms;
                  status encoding drift; country spelling drift
   ===================================================================== */
CREATE OR REPLACE TABLE XELLIA_ML.RAW.CUSTOMER_ACCOUNTS AS
SELECT
  'ACCT_' || LPAD(SEQ4()::string, 6, '0')                                 AS ACCOUNT_ID,
  GET(ARRAY_CONSTRUCT('Nordhaven Pharma A/S','Baltica Generics AB','Rhein Pharma GmbH',
      'Iberia Farma SL','Adriatic Labs d.o.o.','Lakeside Hospital Group','Meridian Wholesale Ltd',
      'Sakura Pharma KK','Ganges Life Sciences Pvt Ltd','Cascade Compounding Inc',
      'Helvetia Sterile AG','Atlas Distribution BV'), UNIFORM(0,11,RANDOM()))::string AS ACCOUNT_NAME,
  GET(ARRAY_CONSTRUCT('Generic Manufacturer','Innovator Pharma','Distributor','Wholesaler',
      'Hospital Pharmacy','CDMO Partner','Compounding Pharmacy'), UNIFORM(0,6,RANDOM()))::string AS ACCOUNT_TYPE,
  -- market block: 6,250 accounts per market, same order as demand generation
  GET(ARRAY_CONSTRUCT('Nordics','DACH','Southern Europe','UK and Ireland','North America',
      'Latin America','Middle East and Africa','Asia Pacific'),
      FLOOR(SEQ4() / 6250))::string                                      AS MARKET,
  CASE WHEN UNIFORM(1,100,RANDOM()) <= 2 THEN NULL
       ELSE GET(ARRAY_CONSTRUCT('Anne Sorensen','Lars Bruun','Katrin Weber','Miguel Torres',
              'Sofia Berg','Johan Andersson','Karin Holm','Peter Madsen','Elin Lund',
              'Rajesh Nair','Yuki Tanaka','David Miller'),
              UNIFORM(0,11,RANDOM()))::string END                        AS PRIMARY_CONTACT_NAME,   -- PII
  LOWER('contact' || SEQ4() || '@example-pharma.com')                     AS PRIMARY_CONTACT_EMAIL, -- PII
  '+45 ' || UNIFORM(10000000,99999999,RANDOM())::string                   AS PRIMARY_CONTACT_PHONE, -- PII
  'DK' || LPAD(UNIFORM(10,99,RANDOM())::string,2,'0')
        || LPAD(UNIFORM(1,99999999,RANDOM())::string,8,'0')
        || LPAD(UNIFORM(1,999999,RANDOM())::string,6,'0')                 AS BANK_ACCOUNT_IBAN,     -- sensitive
  GET(ARRAY_CONSTRUCT('Denmark','denmark','DK','Danmark','Germany','germany','DE','Deutschland',
      'United States','usa','US','U.S.A.'), UNIFORM(0,11,RANDOM()))::string AS COUNTRY,
  GET(ARRAY_CONSTRUCT('Anti-Infective API','Finished Dosage Forms','Ready-to-Use Premix',
      'Contract Manufacturing'), UNIFORM(0,3,RANDOM()))::string          AS PORTFOLIO,
  CASE WHEN UNIFORM(1,100,RANDOM()) <= 3
       THEN GET(ARRAY_CONSTRUCT(-2,0,900,3650), UNIFORM(0,3,RANDOM()))::int
       ELSE GET(ARRAY_CONSTRUCT(30,45,60,90), UNIFORM(0,3,RANDOM()))::int END AS PAYMENT_TERMS_DAYS,
  GET(ARRAY_CONSTRUCT('Active','ACTIVE','active','A','Inactive','INACTIVE','I','Unknown'),
      UNIFORM(0,7,RANDOM()))::string                                     AS ACCOUNT_STATUS,
  DATEADD('day', -UNIFORM(0,1800,RANDOM()), CURRENT_DATE())              AS ONBOARDED_DATE
FROM TABLE(GENERATOR(ROWCOUNT => 50000));

/* =====================================================================
   ORDER_LINES (~2.9M) — 36 complete months of order history.
   Demand per product per market per month = level x market factor x trend
   x seasonality x supply disruption x noise, expanded into order lines.
   INCONSISTENCY: ~1% negative quantity; ~1% null product code; ~2% orphan
                  account; product code case and whitespace drift;
                  ~0.4% order dates in the future
   ===================================================================== */
CREATE OR REPLACE TABLE XELLIA_ML.RAW.ORDER_LINES AS
WITH months AS (
  SELECT SEQ4()                                                              AS MONTH_IDX,
         DATEADD('month', SEQ4() - 36, DATE_TRUNC('month', CURRENT_DATE()))  AS MONTH_START
  FROM TABLE(GENERATOR(ROWCOUNT => 36))
),
markets AS (
  SELECT SEQ4()                                                              AS MARKET_IDX,
         GET(ARRAY_CONSTRUCT(0.90,1.25,0.85,0.70,1.60,0.60,0.55,1.35), SEQ4())::float AS MARKET_FACTOR
  FROM TABLE(GENERATOR(ROWCOUNT => 8))
),
cells AS (
  SELECT
    p.PRODUCT_CODE, p.UNIT_PRICE_EUR, p.BASE_MONTHLY, p.ORDERS_TARGET,
    k.MARKET_IDX, k.MARKET_FACTOR, m.MONTH_IDX, m.MONTH_START,
    (1 + p.GROWTH_YR * m.MONTH_IDX / 12.0)                                       AS TREND,
    (1 + p.SEASON_AMP * SIN(2 * PI() * (m.MONTH_IDX + p.SEASON_PHASE) / 12.0))   AS SEASON,
    CASE WHEN p.DISRUPT_LEN > 0
          AND m.MONTH_IDX BETWEEN p.DISRUPT_START AND p.DISRUPT_START + p.DISRUPT_LEN - 1
         THEN 0.30 ELSE 1.0 END                                                  AS SHOCK,
    (0.88 + UNIFORM(0,1000,RANDOM()) / 1000.0 * 0.24)                            AS NOISE
  FROM XELLIA_ML.RAW._GEN_PRODUCT_PARAMS p, markets k, months m
  WHERE m.MONTH_IDX >= p.LAUNCH_IDX
    AND NOT (p.INTERMITTENT AND UNIFORM(1,100,RANDOM()) <= 30)
),
multiplied AS (
  SELECT c.*, TREND * SEASON * SHOCK * NOISE AS MULT FROM cells c
),
sized AS (
  SELECT
    m.*,
    GREATEST(2, ROUND(m.ORDERS_TARGET * m.MULT))::int                            AS ORDERS_CELL,
    GREATEST(1, ROUND(m.BASE_MONTHLY * m.MARKET_FACTOR * m.MULT
                      / GREATEST(2, ROUND(m.ORDERS_TARGET * m.MULT))))::int      AS QTY_PER_LINE
  FROM multiplied m
),
lines AS (
  SELECT
    s.PRODUCT_CODE, s.UNIT_PRICE_EUR, s.MARKET_IDX, s.MONTH_START,
    CASE WHEN UNIFORM(1,100,RANDOM()) <= 2
         THEN 'ACCT_' || LPAD(UNIFORM(900000,999999,RANDOM())::string, 6, '0')
         ELSE 'ACCT_' || LPAD((s.MARKET_IDX * 6250 + UNIFORM(0,6249,RANDOM()))::string, 6, '0')
    END                                                                          AS ACCOUNT_ID,
    CASE WHEN UNIFORM(1,100,RANDOM()) <= 1 THEN -1 * UNIFORM(1,5,RANDOM())
         ELSE GREATEST(1, ROUND(s.QTY_PER_LINE
                * (0.70 + UNIFORM(0,1000,RANDOM()) / 1000.0 * 0.60)))::int
    END                                                                          AS QUANTITY_UNITS,
    CASE WHEN UNIFORM(1,1000,RANDOM()) <= 4
         THEN DATEADD('day', UNIFORM(30,400,RANDOM()), CURRENT_DATE())
         ELSE DATEADD('day',
                (UNIFORM(0,1000,RANDOM()) / 1000.0 * (DAY(LAST_DAY(s.MONTH_START)) - 1))::int,
                s.MONTH_START)
    END                                                                          AS ORDER_DATE
  FROM sized s, TABLE(GENERATOR(ROWCOUNT => 5400)) g
  WHERE UNIFORM(0,1000000,RANDOM()) < s.ORDERS_CELL / 5400.0 * 1000000
)
SELECT
  'OL_' || UUID_STRING()                                                         AS ORDER_LINE_ID,
  ACCOUNT_ID,
  -- INCONSISTENCY: the same product code arrives in several shapes, and sometimes not at all
  CASE
    WHEN UNIFORM(1,100,RANDOM()) <= 1 THEN NULL
    ELSE CASE UNIFORM(1,20,RANDOM())
           WHEN 1 THEN LOWER(PRODUCT_CODE)
           WHEN 2 THEN PRODUCT_CODE || ' '
           WHEN 3 THEN ' ' || PRODUCT_CODE
           WHEN 4 THEN REPLACE(PRODUCT_CODE, '-', '_')
           WHEN 5 THEN LOWER(REPLACE(PRODUCT_CODE, '-', '_'))
           ELSE PRODUCT_CODE
         END
  END                                                                            AS PRODUCT_CODE,
  ORDER_DATE,
  QUANTITY_UNITS,
  ROUND(QUANTITY_UNITS * UNIT_PRICE_EUR
        * (0.90 + UNIFORM(0,1000,RANDOM()) / 1000.0 * 0.25), 2)                  AS ORDER_VALUE_EUR
FROM lines;

-- INCONSISTENCY: duplicate order lines to detect and clean
INSERT INTO XELLIA_ML.RAW.ORDER_LINES
SELECT * FROM XELLIA_ML.RAW.ORDER_LINES SAMPLE (5000 ROWS);

/* =====================================================================
   SUPPLY_EVENTS — documented production and supply events.
   Some of these coincide with a real drop in demand. Most do not.
   ===================================================================== */
CREATE OR REPLACE TABLE XELLIA_ML.RAW.SUPPLY_EVENTS AS
SELECT
  'EVT_' || LPAD(ROW_NUMBER() OVER (ORDER BY START_DATE, PRODUCT_CODE)::string, 4, '0') AS EVENT_ID,
  PRODUCT_CODE, SITE, EVENT_TYPE, START_DATE, END_DATE, EVENT_NOTE
FROM (
  -- events that coincided with suppressed volumes
  SELECT
    p.PRODUCT_CODE,
    GET(ARRAY_CONSTRUCT('Copenhagen','Oslo','Budapest','Zagreb','Cleveland'), UNIFORM(0,4,RANDOM()))::string AS SITE,
    GET(ARRAY_CONSTRUCT('Raw Material Delay','Batch Failure','Allocation','Regulatory Hold'), UNIFORM(0,3,RANDOM()))::string AS EVENT_TYPE,
    DATEADD('month', p.DISRUPT_START - 36, DATE_TRUNC('month', CURRENT_DATE()))                AS START_DATE,
    DATEADD('day', -1, DATEADD('month', p.DISRUPT_START + p.DISRUPT_LEN - 36, DATE_TRUNC('month', CURRENT_DATE()))) AS END_DATE,
    GET(ARRAY_CONSTRUCT(
      'Supply constrained; customers were placed on allocation for the period.',
      'Fermentation yield came in below plan; allocation applied across all markets.',
      'Batch rejected at release; recovery took ' || UNIFORM(3,10,RANDOM())::string || ' weeks.',
      'Raw material delivery delayed by the supplier; output reduced for the period.',
      'Output held pending a regulatory response; customers notified in writing.',
      'Capacity diverted to a validation campaign; committed volumes were prioritised.'
    ), UNIFORM(0,5,RANDOM()))::string                                                          AS EVENT_NOTE
  FROM XELLIA_ML.RAW._GEN_PRODUCT_PARAMS p
  WHERE p.DISRUPT_LEN > 0
  UNION ALL
  -- routine events with no volume impact
  SELECT
    (SELECT PRODUCT_CODE FROM XELLIA_ML.RAW._GEN_PRODUCT_PARAMS SAMPLE (1 ROWS)),
    GET(ARRAY_CONSTRUCT('Copenhagen','Oslo','Budapest','Zagreb','Cleveland'), UNIFORM(0,4,RANDOM()))::string,
    GET(ARRAY_CONSTRUCT('Planned Maintenance','Line Qualification','Audit','Packaging Change'), UNIFORM(0,3,RANDOM()))::string,
    DATEADD('month', UNIFORM(-35,-1,RANDOM()), DATE_TRUNC('month', CURRENT_DATE())),
    DATEADD('day', UNIFORM(5,25,RANDOM()), DATEADD('month', UNIFORM(-35,-1,RANDOM()), DATE_TRUNC('month', CURRENT_DATE()))),
    GET(ARRAY_CONSTRUCT(
      'Routine activity, completed without impact on customer supply.',
      'Planned shutdown; inventory was built ahead, so no customer impact.',
      'Line qualification completed on schedule.',
      'Audit closed with no critical findings.',
      'Packaging change implemented; customers notified ' || UNIFORM(4,12,RANDOM())::string || ' weeks in advance.',
      'Preventive maintenance completed within the planned window.'
    ), UNIFORM(0,5,RANDOM()))::string
  FROM TABLE(GENERATOR(ROWCOUNT => 36))
);

/* ---------- profile ---------- */
SELECT 'ORDER_LINES' AS tbl, COUNT(*) AS row_count FROM XELLIA_ML.RAW.ORDER_LINES
UNION ALL SELECT 'CUSTOMER_ACCOUNTS', COUNT(*) FROM XELLIA_ML.RAW.CUSTOMER_ACCOUNTS
UNION ALL SELECT 'SUPPLY_EVENTS', COUNT(*) FROM XELLIA_ML.RAW.SUPPLY_EVENTS
UNION ALL SELECT 'PRODUCTS', COUNT(*) FROM XELLIA_ML.RAW.PRODUCTS
ORDER BY row_count DESC;

-- remove the hidden generating structure + the generation warehouse
DROP TABLE IF EXISTS XELLIA_ML.RAW._GEN_PRODUCT_PARAMS;
USE WAREHOUSE XELLIA_ML_WH;
DROP WAREHOUSE IF EXISTS XELLIA_GEN_WH;
