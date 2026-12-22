# Data Cleaning Notes

Every issue found in the raw data, how it was found, and what was done about it.
The raw files are two tables from the Kaggle dataset *UnionBank PH UITF 5+ yrs Daily Data*:
a daily price table (21,239 rows) and a fund lookup table (10 rows).

## Summary

| # | Where | Issue | Action | Rows |
|---|-------|-------|--------|------|
| 1 | Excel | Exact duplicate rows | Removed | 21,239 to 13,228 (8,011 removed) |
| 2 | Excel | One impossible price | Removed | 13,228 to 13,227 (1 removed) |
| 3 | Excel | Inconsistent currency labels in the fund table | Standardized | 10 rows edited |
| 4 | PostgreSQL | 16 fund-date pairs with conflicting rows | Kept one row where the price matched, dropped both where it did not | 13,198 to *[fill in: run `SELECT COUNT(*) FROM daily_prices_clean;`]* |
| 5 | PostgreSQL | Swapped prices for funds 205 and 206 on 2022-09-19 | Removed both rows | 13,200 to 13,198 (2 removed) |
| 6 | Analysis | `ytd` and `yoy` on mixed scales | Not used; returns calculated from NAVPU | n/a |

## Details

### 1. Exact duplicates (Excel)
- **How found:** row counts per fund. Six of the ten funds had about 2,100 to 2,760 rows, against about 1,370 for the other four, which is roughly double for the same date range. Sorted views showed identical rows listed twice, for example fund 346 on 2020-03-23.
- **Action:** *Data > Remove Duplicates* with all five columns selected, so only rows identical in every column were removed.
- **Result:** Excel reported 8,011 duplicates removed and 13,228 unique rows remaining (21,239 in total, so nothing was lost by accident). After the fix, every fund had a similar row count (1,048 to 1,362).

### 2. Impossible price (Excel)
- **How found:** sorting NAVPU from largest to smallest. Fund 205 on 2021-11-03 had a NAVPU of 117,192,126. The next largest price in the whole table was about 660, from a different fund.
- **Why it is an error:** the same row had small, ordinary `ytd` (0.0052) and `yoy` (0.042) values, which would be impossible if the price had really jumped to 117 million.
- **Action:** deleted the single row.

### 3. Currency labels (Excel)
- The fund table had four spellings for two currencies ("Philippine Peso" and "Philippine Pesos", "United States Dollars" and "US Dollar").
- **Action:** standardized to "Philippine Peso" and "United States Dollars".

### 4. Conflicting fund-date rows (PostgreSQL)
- **How found:** after loading, this query was expected to return nothing, because each fund should have one price per date. It returned 16 rows:
  ```sql
  SELECT portfolio_id, date, COUNT(*)
  FROM daily_prices
  GROUP BY portfolio_id, date
  HAVING COUNT(*) > 1;
  ```
  These were not exact copies (Excel had already removed those), so they differed in at least one column.
- **Two types:**
  - *Same price, different `ytd`/`yoy` scale.* For example fund 134 on 2019-05-10 had NAVPU 264.931968 in both rows, with `ytd` 7.44 in one and 0.0744 in the other. The price is trustworthy, so one row was kept.
  - *Different prices on the same date.* Examples: fund 134 on 2022-10-04 (152.06 vs 298.71), fund 182 on 2022-10-05 (90.01 vs 248.65), and smaller gaps for funds 205 and 206 on 2019-05-31 and 2020-03-18. There is no way to tell which price is correct, so both rows were dropped. One missing day out of about 1,300 per fund does not change the results.
- **Action:** built a new table, `daily_prices_clean`, with `HAVING MIN(navpu) = MAX(navpu)`. The original `daily_prices` table was left untouched.
- **Check:** the duplicate query now returns no rows.

### 5. Swapped prices on 2022-09-19 (PostgreSQL)
- **How found:** reviewing the largest one-day price moves. Funds 180 and 182 had their worst days in March 2020, which matches the COVID crash, so those are real. Funds 205 and 206 showed 9% to 10% one-day drops around 2022-09-19/20 that looked wrong for diversified funds.
- **Evidence:** checking the prices around those dates showed both funds reverting right away.

  | Fund | 09-16 | 09-19 | 09-20 |
  |------|-------|-------|-------|
  | 205 | 94.33 | **103.49** | 93.69 |
  | 206 | 103.63 | **94.20** | 102.94 |

  On 09-19 each fund's price looks like the other fund's price. This is an inference from the pattern, not something the source states.
- **Action:** removed both rows (2 rows) from `daily_prices_clean`. The values were deleted and not swapped back, because swapping assumes a cause that cannot be confirmed.

### Checked and kept
- **March 2020 drops** (funds 180 and 182, up to about -12% in a day): consistent with the COVID market crash.
- **2020-04-16** (funds 180 and 182 both fell about 6.9% the same day): two stock funds moving together, consistent with a market-wide move.

### 6. `ytd` and `yoy` columns
- Some rows store these as percentages (7.44) and others as fractions (0.0744), so they are not reliable. `yoy` is also empty by design for a fund's first year.
- **Action:** all returns in this project are calculated from NAVPU, and `ytd`/`yoy` are not used.

## Things left as they are
- **Missing dates** (weekends and holidays): expected for a trading-day series, so no rows were filled in.
- **Empty `yoy` values** in 2018 and 2019: expected, because there is no prior year to compare against.
- **Funds with different start dates:** fund 206 launched in August 2018 and fund 346 in October 2019. Yearly growth is annualized so they can be compared, and the dashboard notes the later start.

## Limitations
- The data comes from a public Kaggle upload and was **not verified against official UnionBank records**.
- The data ends in **January 2024**.
- Total and yearly growth use each fund's first and last date, so they depend on those dates. A different window could change the ranking, especially for stock funds.
- The COVID windows (peak in Jan-Feb 2020, low in Mar-Apr 2020) are the author's choice. "Recovered" means the first day the price reached the earlier high, not that it stayed there.
- PHP and USD funds are shown in percentages, each in its own currency, so they are not perfectly comparable.
