-- =====================================================================
-- UnionBank UITF Performance Analysis (2018-2024)
-- PostgreSQL script: schema, load checks, cleaning, analysis
--
-- Author : Kyle Clemente
-- Data   : Kaggle, "UnionBank PH UITF 5+ yrs Daily Data" (bwandowando)
--
-- Run order: sections 1 to 6, top to bottom.
-- The two CSVs were first cleaned in Excel (see cleaning_notes.md):
--   daily_prices_clean.csv  (13,227 rows)
--   funds_clean.csv         (10 rows)
-- Sections 5 and 6 produce the result sets exported as CSV for Tableau.
-- =====================================================================


-- =====================================================================
-- 1. SCHEMA
-- =====================================================================

CREATE TABLE funds (
    portfolio_id                 INT PRIMARY KEY,
    portfolio_title              TEXT,
    portfolio_description        TEXT,
    portfolio_launchdate         DATE,
    portfolio_currency           TEXT,
    portfolio_minimum_investment NUMERIC,
    portfolio_risk               TEXT,
    category_id                  INT,
    category_group               TEXT
);

CREATE TABLE daily_prices (
    portfolio_id INT,
    date         DATE,
    navpu        NUMERIC,   -- net asset value per unit (the fund's price)
    ytd          NUMERIC,
    yoy          NUMERIC
);

-- Load the CSVs. In pgAdmin: right-click the table > Import/Export Data
-- (format CSV, header ON, delimiter comma). psql equivalent:
--   \copy funds        FROM 'funds_clean.csv'        WITH (FORMAT csv, HEADER true);
--   \copy daily_prices FROM 'daily_prices_clean.csv' WITH (FORMAT csv, HEADER true);


-- =====================================================================
-- 2. LOAD CHECKS
-- =====================================================================

SELECT COUNT(*) FROM funds;           -- expect 10
SELECT COUNT(*) FROM daily_prices;    -- expect 13,227

-- Rows per fund (expect roughly 1,300-1,360; fund 346 launched later, about 1,048)
SELECT portfolio_id, COUNT(*) AS rows_per_fund
FROM daily_prices
GROUP BY portfolio_id
ORDER BY portfolio_id;

-- Date range per fund
SELECT portfolio_id, MIN(date) AS first_date, MAX(date) AS last_date
FROM daily_prices
GROUP BY portfolio_id
ORDER BY portfolio_id;

-- Join check: every fund id in the price table should match the lookup
SELECT f.portfolio_title, f.portfolio_risk, COUNT(*) AS days_of_data
FROM daily_prices d
JOIN funds f ON d.portfolio_id = f.portfolio_id
GROUP BY f.portfolio_title, f.portfolio_risk
ORDER BY days_of_data DESC;


-- =====================================================================
-- 3. CLEANING: CONFLICTING FUND-DATE ROWS
-- The Excel step removed exact duplicates, but 16 fund-date pairs still
-- had two rows each, with different values in at least one column.
-- =====================================================================

-- 3a. Find the conflicts (expect 16 rows)
SELECT portfolio_id, date, COUNT(*)
FROM daily_prices
GROUP BY portfolio_id, date
HAVING COUNT(*) > 1;

-- 3b. Look at both rows of each pair (expect 32 rows)
SELECT d.*
FROM daily_prices d
JOIN (
    SELECT portfolio_id, date
    FROM daily_prices
    GROUP BY portfolio_id, date
    HAVING COUNT(*) > 1
) x ON d.portfolio_id = x.portfolio_id AND d.date = x.date
ORDER BY d.portfolio_id, d.date;

-- Two kinds of conflict were found:
--   (a) same NAVPU, but ytd/yoy written on different scales
--       (for example 7.44 vs 0.0744). The price is the same, so keep one row.
--   (b) different NAVPU for the same fund and date
--       (for example fund 134 on 2022-10-04: 152.06 vs 298.71).
--       There is no way to tell which is right, so drop both rows.

-- 3c. Build the cleaned table. Original daily_prices stays untouched.
CREATE TABLE daily_prices_clean AS
SELECT portfolio_id,
       date,
       MIN(navpu) AS navpu,
       MIN(ytd)   AS ytd,
       MIN(yoy)   AS yoy
FROM daily_prices
GROUP BY portfolio_id, date
HAVING MIN(navpu) = MAX(navpu);

-- Row count after step 3c
SELECT COUNT(*) FROM daily_prices_clean;

-- Should return no rows: one price per fund per date
SELECT portfolio_id, date, COUNT(*)
FROM daily_prices_clean
GROUP BY portfolio_id, date
HAVING COUNT(*) > 1;


-- =====================================================================
-- 4. CLEANING: REVIEW OF EXTREME ONE-DAY MOVES
-- A bad price would show up as a huge one-day move that reverses.
-- =====================================================================

-- 4a. Ten largest one-day drops among the funds with the biggest moves
SELECT portfolio_id, date, navpu,
       navpu / LAG(navpu) OVER (PARTITION BY portfolio_id ORDER BY date) - 1 AS daily_return
FROM daily_prices_clean
WHERE portfolio_id IN (205, 206, 180, 182)
ORDER BY daily_return
LIMIT 10;

-- Result: the biggest drops for funds 180 and 182 fall in March 2020
-- (the COVID crash), so they are real. The big moves for funds 205 and 206
-- fall around 2022-09-19/20. Check the prices around those dates:

SELECT portfolio_id, date, navpu
FROM daily_prices_clean
WHERE (portfolio_id = 205 AND date BETWEEN '2022-09-14' AND '2022-09-23')
   OR (portfolio_id = 206 AND date BETWEEN '2022-09-13' AND '2022-09-26')
ORDER BY portfolio_id, date;

-- On 2022-09-19 the two funds' prices look swapped: fund 205 jumps up to
-- 103.49 between 94.33 and 93.69, and fund 206 drops to 94.20 between
-- 103.63 and 102.94. Both reverse the next day, so both rows are removed.

-- 4b. Remove the two suspect rows (expect DELETE 2)
DELETE FROM daily_prices_clean
WHERE portfolio_id IN (205, 206) AND date = '2022-09-19';

-- 4c. The 2020-04-16 drop (about -6.9% for funds 180 and 182) was checked
-- and kept: both funds fell by almost the same amount on the same day,
-- consistent with a market-wide move.
SELECT portfolio_id, date, navpu
FROM daily_prices_clean
WHERE portfolio_id IN (180, 182)
  AND date BETWEEN '2020-04-13' AND '2020-04-20'
ORDER BY portfolio_id, date;

-- Note: ytd and yoy are NOT used in the analysis. Some rows store them as
-- percentages and others as fractions, so all returns are calculated from NAVPU.


-- =====================================================================
-- 5. ANALYSIS (export each result as CSV for Tableau)
-- =====================================================================

-- 5.1 Growth: total and average yearly growth per fund
--     -> fund_growth.csv
WITH bounds AS (
    SELECT portfolio_id,
           MIN(date) AS first_date,
           MAX(date) AS last_date
    FROM daily_prices_clean
    GROUP BY portfolio_id
)
SELECT f.portfolio_title,
       f.portfolio_currency,
       f.portfolio_risk,
       b.first_date,
       b.last_date,
       p1.navpu AS start_price,
       p2.navpu AS end_price,
       ROUND((p2.navpu / p1.navpu - 1) * 100, 2) AS total_growth_pct,
       ROUND((POWER(p2.navpu / p1.navpu, 365.25 / (b.last_date - b.first_date)) - 1) * 100, 2) AS yearly_growth_pct
FROM bounds b
JOIN daily_prices_clean p1 ON p1.portfolio_id = b.portfolio_id AND p1.date = b.first_date
JOIN daily_prices_clean p2 ON p2.portfolio_id = b.portfolio_id AND p2.date = b.last_date
JOIN funds f ON f.portfolio_id = b.portfolio_id
ORDER BY f.portfolio_currency, yearly_growth_pct DESC;


-- 5.2 Volatility: standard deviation of daily returns, annualised (x sqrt(252))
--     -> fund_volatility.csv
WITH daily_returns AS (
    SELECT portfolio_id,
           date,
           navpu / LAG(navpu) OVER (PARTITION BY portfolio_id ORDER BY date) - 1 AS daily_return
    FROM daily_prices_clean
)
SELECT f.portfolio_title,
       f.portfolio_currency,
       f.portfolio_risk,
       COUNT(r.daily_return) AS days_used,
       ROUND(STDDEV(r.daily_return) * SQRT(252::NUMERIC) * 100, 2) AS yearly_volatility_pct,
       ROUND(MIN(r.daily_return) * 100, 2) AS worst_day_pct,
       ROUND(MAX(r.daily_return) * 100, 2) AS best_day_pct
FROM daily_returns r
JOIN funds f ON f.portfolio_id = r.portfolio_id
WHERE r.daily_return IS NOT NULL
GROUP BY f.portfolio_title, f.portfolio_currency, f.portfolio_risk
ORDER BY f.portfolio_currency, yearly_volatility_pct DESC;


-- 5.3 COVID crash: pre-crash high, crash low, and days to get back to the high
--     Peak window   : 2020-01-01 to 2020-02-29
--     Trough window : 2020-03-01 to 2020-04-30
--     "Recovered"   : first day after the low when NAVPU >= the pre-crash high
--     A NULL recovery_date means the fund had not recovered by the end of the data.
--     -> covid_crash.csv
WITH peak AS (
    SELECT portfolio_id, MAX(navpu) AS peak_price
    FROM daily_prices_clean
    WHERE date BETWEEN '2020-01-01' AND '2020-02-29'
    GROUP BY portfolio_id
),
trough AS (
    SELECT DISTINCT ON (portfolio_id)
           portfolio_id, date AS trough_date, navpu AS trough_price
    FROM daily_prices_clean
    WHERE date BETWEEN '2020-03-01' AND '2020-04-30'
    ORDER BY portfolio_id, navpu ASC
),
recovery AS (
    SELECT t.portfolio_id, MIN(d.date) AS recovery_date
    FROM trough t
    JOIN peak p ON p.portfolio_id = t.portfolio_id
    JOIN daily_prices_clean d
      ON d.portfolio_id = t.portfolio_id
     AND d.date > t.trough_date
     AND d.navpu >= p.peak_price
    GROUP BY t.portfolio_id
)
SELECT f.portfolio_title,
       f.portfolio_currency,
       f.portfolio_risk,
       ROUND(p.peak_price, 2) AS peak_price,
       t.trough_date,
       ROUND(t.trough_price, 2) AS trough_price,
       ROUND((t.trough_price / p.peak_price - 1) * 100, 2) AS crash_drop_pct,
       r.recovery_date,
       r.recovery_date - t.trough_date AS days_to_recover
FROM peak p
JOIN trough t ON t.portfolio_id = p.portfolio_id
JOIN funds f ON f.portfolio_id = p.portfolio_id
LEFT JOIN recovery r ON r.portfolio_id = p.portfolio_id
ORDER BY f.portfolio_currency, crash_drop_pct;


-- =====================================================================
-- 6. PRICE HISTORY FOR THE TREND CHART
-- Each fund is rescaled to start at 100, so funds with different price
-- levels (about 1 to 600) and currencies can share one chart.
--     -> price_history.csv  (about 13,200 rows)
-- =====================================================================
SELECT f.portfolio_title,
       f.portfolio_currency,
       f.portfolio_risk,
       d.date,
       d.navpu,
       ROUND(d.navpu / FIRST_VALUE(d.navpu) OVER (PARTITION BY d.portfolio_id ORDER BY d.date) * 100, 2) AS indexed_price
FROM daily_prices_clean d
JOIN funds f ON f.portfolio_id = d.portfolio_id
ORDER BY f.portfolio_title, d.date;
