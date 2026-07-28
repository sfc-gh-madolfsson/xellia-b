# Demand Forecasting for Supply Planning
**Track B · Machine Learning**

> **Xellia — Cortex Code Buildathon.** Everything runs inside Snowsight — **nothing to download.** Open each SQL file below, click the **copy icon** (top-right), paste into a Snowsight **SQL worksheet**, and **Run All**. All data is synthetic.

---

## Setup (run these first)

1. Open a **Snowsight SQL worksheet**, paste [`setup/00_provision.sql`](setup/00_provision.sql), **Run All**.
2. New worksheet, paste [`setup/01_data.sql`](setup/01_data.sql), **Run All** (~1–3 min).
3. Open a **Workspace** and start building with Cortex Code.

New to prompting Cortex Code? [Prompting primer](shared/prompting-primer.md) ·
Deploying the app: [Streamlit on SPCS](shared/streamlit-spcs-deploy.md)

---

## The brief

You are working in commercial planning and you have been asked to build a demand forecast for the business.
Today the volume numbers that go into supply planning come out of a spreadsheet built on last year plus a
percentage, so campaigns get scheduled against a number nobody really believes. When the forecast is too
low we put customers on allocation and they qualify a second source; when it is too high we tie up
fermentation capacity we could have sold. The business wants a forecast of demand per product and market
that it can plan against, with an honest statement of how wrong it is likely to be. This forecast will be
used to commit capacity, so the data behind it needs to be correct and governed, and the whole thing needs
to land in a Streamlit in Snowflake application that gives users everything they need to get value from it.

## What you're given

Database `XELLIA_ML`, schema `RAW`:

| Table | Rows | What it is |
|---|---|---|
| `ORDER_LINES` | ~2.9M | 36 complete months of order lines — account, product, date, quantity, value. |
| `CUSTOMER_ACCOUNTS` | 50k | Who buys, what type of account, and which market they sit in. Contains PII. |
| `PRODUCTS` | 14 | The portfolio — API, finished dosage form and ready-to-use premix. |
| `SUPPLY_EVENTS` | ~40 | Documented production and supply events, with dates and sites. |

Work out what's actually in there before you build on it.

## Here are the requirements for the forecast and application

1. Analyse the order history and work out what sort of forecasting approach gives the most reliable
   monthly demand forecast per product and market. You choose the approach, the horizon and the level you
   forecast at, and be ready to explain why.
2. Show how good the forecast actually is by holding back recent months and forecasting them, so the
   business knows the error it is accepting per product before it commits capacity.
3. Explain the forecast in business terms — which products and markets are growing or declining, where
   seasonality bites, and which parts of the history should not be treated as normal demand.
4. Make sure no PII reaches the model or the application — classify it, protect it with **masking
   policies**, and leave behind something someone else can run to confirm it.
5. Measure the data quality with **data metric functions** rather than one-off queries, and show those
   results in the final application so users can trust what they're looking at.
6. Run the whole ML flow in Snowflake using **Python notebooks in Snowflake** — including any data
   engineering you need — and register the finished model in the **Model Registry**.
7. Build a **Streamlit in Snowflake** application that shows all of the above requirements are met, along
   with as much business value from the forecast as you can, in a highly visual and appealing way.

## Nice to have

- Manage your features in the **Feature Store** rather than ad-hoc SQL.
- Try more than one approach and track the comparison as experiments.
- Use the supply events as an input so the model knows which dips were self-inflicted.
- Let someone ask about the forecast in natural language.
- Check whether the forecast still holds as new months arrive.
- Turn what you built into a reusable skill so the next person runs it in one command.

## Toolbox

Skills that are relevant here. No particular order — use them if they help.

`/machine-learning` · `/snowflake-notebooks` · `/data-quality` · `/data-governance` ·
`/snowpark-python` · `/developing-with-streamlit-in-snowflake` · `/sql-author` · `/skill-development`

## Watch out

This data came out of real source systems, not a textbook. The same product code arrives in several
shapes, so the obvious grouping will split one product into several series. Some rows are dated in the
future, some quantities are negative, and a few products spent two or three months on allocation — forecast
that history naively and you will plan for an outage that already ended.

---

**Objects:** DB `XELLIA_ML` · Warehouse `XELLIA_ML_WH` · Compute pool `XELLIA_ML_POOL`
