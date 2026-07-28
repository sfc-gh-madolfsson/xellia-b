/* =====================================================================
   Xellia — CORTEX CODE BUILDATHON · Track B (Machine Learning)
   PROVISION  (repo file 00)  —  run this FIRST, then 01_data.sql
   ---------------------------------------------------------------------
   Problem: forecast monthly demand per product and market so commercial
   and supply planning can commit to volumes with confidence instead of
   arguing about last year's spreadsheet.
   Snowflake notebooks + Model Registry + a Streamlit app.

   Run as ACCOUNTADMIN (or your admin-like role). Creates account settings,
   a warehouse (model training + queries), and a compute pool for the final
   Streamlit-on-SPCS app. 01_data.sql creates the database + data.
   ===================================================================== */

USE ROLE ACCOUNTADMIN;   -- or your admin-like role

------------------------------------------------------------------------
-- 1. Account settings for Cortex Code / Cortex AI
------------------------------------------------------------------------
ALTER ACCOUNT SET CORTEX_ENABLED_CROSS_REGION = 'AWS_EU';   -- broaden per your residency policy
GRANT DATABASE ROLE SNOWFLAKE.COPILOT_USER      TO ROLE SYSADMIN;
GRANT DATABASE ROLE SNOWFLAKE.CORTEX_USER       TO ROLE SYSADMIN;
GRANT DATABASE ROLE SNOWFLAKE.CORTEX_AGENT_USER TO ROLE SYSADMIN;
-- MANUAL (one-time, UI): Snowsight > AI/ML > Agents > Settings > enable Web search.

------------------------------------------------------------------------
-- 2. Warehouse — feature engineering, model training and queries.
--    MEDIUM handles this data; bump to LARGE if training is slow.
------------------------------------------------------------------------
CREATE WAREHOUSE IF NOT EXISTS XELLIA_ML_WH
  WAREHOUSE_SIZE = 'MEDIUM' AUTO_SUSPEND = 60 AUTO_RESUME = TRUE INITIALLY_SUSPENDED = FALSE;

------------------------------------------------------------------------
-- 3. Compute pool — runs the final Streamlit-in-Snowflake app on SPCS
--    (container runtime, no Docker). Also usable for Container Runtime
--    notebooks if you want distributed/GPU training (stretch).
------------------------------------------------------------------------
CREATE COMPUTE POOL IF NOT EXISTS XELLIA_ML_POOL
  MIN_NODES = 1 MAX_NODES = 1 INSTANCE_FAMILY = CPU_X64_XS AUTO_SUSPEND_SECS = 300;

------------------------------------------------------------------------
-- 4. Verify
------------------------------------------------------------------------
SHOW COMPUTE POOLS LIKE 'XELLIA_ML_POOL';   -- expect STARTING then ACTIVE/IDLE
SHOW WAREHOUSES LIKE 'XELLIA_ML_WH';
-- Next: run 01_data.sql, then open a Workspace notebook and start on the PRD.
