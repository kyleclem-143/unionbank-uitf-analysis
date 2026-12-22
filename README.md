# UnionBank UITF Performance Analysis (2018-2024)

An end-to-end analytics project on 10 UnionBank unit investment trust funds (UITFs): cleaning raw price data in **Excel**, analyzing it in **PostgreSQL**, and presenting the results in a **Tableau Public** dashboard.

**Live dashboard:** [Open in Tableau Public](https://public.tableau.com/app/profile/francis.clemente8655/viz/UnionBankUITFPerformance2018-2024/UnionUITFPerformance2018-2024?publish=yes)

![Dashboard preview](dashboard.png)

## Questions

1. **Growth:** how did each fund's value change from May 2018 to January 2024?
2. **Risk vs. reward:** did the riskier funds earn more for their extra volatility?
3. **COVID crash:** how far did each fund fall in early 2020, and how long did it take to get back to its pre-crash high?

## Key findings

- **Higher risk was not rewarded from May 2018 to January 2024.** The two most volatile funds (annual volatility of about 20%), the PHP Equity Fund and the PSE Index Tracker Fund, lost about 2.1% and 1.7% a year. Fixed income funds earned between 2.2% and 6.7% a year with far less price movement.
- **The COVID crash hit stock funds hardest.** The PSE Index Tracker fell 39.5% and had not recovered its pre-crash high by January 2024. The PHP Equity Fund fell 39.3% and needed 600 days.
- **Fixed income funds barely noticed.** They fell 6% or less and were back at their highs in 15 to 78 days.

| Fund | Risk level | Yearly growth | Volatility | COVID drop | Days to recover |
|---|---|---|---|---|---|
| PHP Tax Exempt Fixed Income | Moderately Conservative | +6.72% | 4.14% | -5.18% | 20 |
| PHP Fixed Income | Moderately Conservative | +4.50% | 4.07% | -4.08% | 15 |
| PHP Short Term Fixed Income | Moderately Conservative | +3.08% | 0.76% | -0.43% | 15 |
| USD Fixed Income | Moderately Conservative | +2.77% | 3.22% | -5.91% | 78 |
| USD Short Term Fixed Income* | Moderately Conservative | +2.24% | 1.02% | -1.33% | 50 |
| PHP Balanced | Aggressive | +2.25% | 10.62% | -21.12% | 236 |
| PHP Capital Accumulation | Moderately Aggressive | +1.78% | 7.12% | -13.44% | 134 |
| USD Capital Accumulation | Moderately Aggressive | +0.01% | 6.98% | -14.45% | 231 |
| PSE Index Tracker | Aggressive | -1.65% | 20.65% | -39.53% | not recovered |
| PHP Equity | Aggressive | -2.08% | 20.02% | -39.34% | 600 |

\*Launched in October 2019, so its growth covers a shorter period.

## Data

- **Source:** Kaggle, [UnionBank PH UITF 5+ yrs Daily Data](https://www.kaggle.com/datasets/bwandowando/unionbank-uitf-5-yrs-daily-data?select=DailyHistorical.csv) by bwandowando. License: https://creativecommons.org/publicdomain/zero/1.0/.
- **Contents:** daily price per unit (NAVPU) for 10 funds, plus a fund lookup table (name, currency, risk level).
- **Size:** 21,239 raw rows, 13,000+ after cleaning. Dates run from May 2018 to January 2024.
- The raw files are not included in this repository. Download them from the link above.

## Data cleaning

The raw data had duplicates, conflicting rows, one impossible price and inconsistent labels. Full details are in [cleaning_notes.md](cleaning_notes.md). In short:

- Removed **8,011 exact duplicate rows** (21,239 to 13,228).
- Removed **1 impossible price** (117,192,126 for a fund that trades around 100).
- Standardized currency labels in the fund table.
- Found **16 fund-date pairs with conflicting rows** after loading into PostgreSQL. Kept one row where the price matched, and dropped both where it did not.
- Found **swapped prices** for two funds on 2022-09-19 and removed those 2 rows.

## Method

All metrics are calculated from NAVPU. Full queries are in [uitf_analysis.sql](uitf_analysis.sql).

- **Yearly growth:** `(last price / first price) ^ (365.25 / days) - 1`, so funds with different start dates can be compared.
- **Volatility:** standard deviation of daily returns (using `LAG()`), multiplied by the square root of 252 trading days.
- **COVID crash:** the pre-crash high is the maximum price in Jan-Feb 2020, the low is the minimum in Mar-Apr 2020, and a fund counts as recovered on the first day after the low when its price reaches the earlier high.

SQL features used: CTEs, window functions (`LAG`, `FIRST_VALUE`), `DISTINCT ON`, joins, `HAVING`, and `STDDEV`.

## Project structure

```
.
├── README.md
├── sql/
│   └── uitf_analysis.sql      schema, cleaning, validation, analysis queries
├── docs/
│   └── cleaning_notes.md      every data issue found and how it was handled
└── images/
    └── dashboard.png          screenshot of the Tableau dashboard
```

## How to reproduce

1. Download the dataset from Kaggle and clean it in Excel as described in `cleaning_notes.md` (steps 1 to 3).
2. Create a PostgreSQL database and run `sql/uitf_analysis.sql` from the top. Import the two CSVs where the script says to.
3. Run the queries in section 5 and 6 and export each result as CSV.
4. Open the CSVs in Tableau Public and rebuild the charts.

## Limitations

- The data is from a public Kaggle upload and was not checked against official UnionBank records.
- It ends in January 2024.
- Growth figures depend on the start and end dates chosen. A different window could change the ranking, especially for stock funds.
- The COVID windows are my own choice, and "recovered" means the first day the price touched the earlier high.
- Growth is shown as a percentage in each fund's own currency, so PHP and USD funds are not perfectly comparable.
- This analysis describes past performance only. It does not explain why funds moved as they did, and it is **not investment advice**.

## Tools

Excel (cleaning) · PostgreSQL / pgAdmin (analysis) · Tableau Public (dashboard)

## Author

Kyle Clemente

*Independent portfolio project, not affiliated with UnionBank.*
