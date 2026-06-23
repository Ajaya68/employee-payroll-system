/*==============================================================================
  EMPLOYEE PAYROLL SYSTEM  |  run_all.sql
  -----------------------------------------------------------------------------
  Master script. Executes the entire project in dependency order.

  Usage (SQL*Plus / SQLcl):
      SQL> @run_all.sql
==============================================================================*/

PROMPT  >>>  [1/8] Schema ...
@01_schema.sql
PROMPT  >>>  [2/8] Sample data ...
@02_sample_data.sql
PROMPT  >>>  [3/8] Functions ...
@03_functions.sql
PROMPT  >>>  [4/8] Procedures ...
@04_procedures.sql
PROMPT  >>>  [5/8] Triggers ...
@05_triggers.sql
PROMPT  >>>  [6/8] Package ...
@06_payroll_pkg.sql
PROMPT  >>>  [7/8] Demo ...
@08_demo.sql
PROMPT  >>>  [8/8] Reports ...
@07_reports.sql
PROMPT  ============================================================
PROMPT  >>>  Employee Payroll System - build & run finished.
PROMPT  ============================================================
