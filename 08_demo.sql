/*==============================================================================
  EMPLOYEE PAYROLL SYSTEM  |  08_demo.sql
  -----------------------------------------------------------------------------
  End-to-end demo / smoke test. Exercises every feature and prints results.

  Run AFTER: 01..07  (or use the @ run-all master script)
==============================================================================*/

SET SERVEROUTPUT ON SIZE UNLIMITED
SET FEEDBACK ON

PROMPT  ############################################################
PROMPT  #            EMPLOYEE PAYROLL SYSTEM  -  DEMO             #
PROMPT  ############################################################

/* ---- 1. Verify reference counts --------------------------------------------*/
PROMPT  >> Master counts:
SELECT (SELECT COUNT(*) FROM departments)  AS departments,
       (SELECT COUNT(*) FROM employees)     AS employees,
       (SELECT COUNT(*) FROM salary_grade)  AS grades,
       (SELECT COUNT(*) FROM attendance)    AS attendance_rows
  FROM dual;

/* ---- 2. Working-day helper ------------------------------------------------*/
PROMPT  >> Working days in May 2026:
SELECT fn_working_days(5, 2026) AS working_days FROM dual;

/* ---- 3. Single-employee net pay (function) --------------------------------*/
PROMPT  >> Net pay preview (emp 1, May 2026):
SELECT fn_gross_pay(1,5,2026)        AS gross,
       fn_total_deductions(1,5,2026) AS deductions,
       fn_net_pay(1,5,2026)          AS net
  FROM dual;

/* ---- 4. Run the monthly batch via the package -----------------------------*/
BEGIN
    payroll_pkg.generate_monthly_payroll(p_month => 5, p_year => 2026);
END;
/

/* ---- 5. Single-employee procedure on a brand-new employee -----------------*/
BEGIN
    sp_add_employee(
        p_first=>'Kabir', p_last=>'Nair',
        p_email=>'kabir.nair@payroll.com', p_phone=>'9810000007',
        p_hire_date=>DATE '2026-04-01', p_job=>'Junior Analyst',
        p_dept_id=>30, p_grade_id=>1, p_salary=>30000);

    -- mark a few days present
    FOR d IN 1..5 LOOP
        sp_mark_attendance(7, TO_DATE('2026-05-'||LPAD(d,2,'0'),'YYYY-MM-DD'),
                           'PRESENT',
                           TO_TIMESTAMP('09:00','HH24:MI'),
                           TO_TIMESTAMP('18:00','HH24:MI'));
    END LOOP;

    sp_process_employee_payroll(7, 5, 2026);
END;
/

/* ---- 6. Trigger test: try updating a PAID payroll (should fail) -----------
   First settle, then attempt an illegal edit. Errors are expected.        */
EXEC payroll_pkg.settle_batch_paid(5, 2026);

PROMPT  >> Attempting to edit a PAID payroll (expect ORA-20060):
BEGIN
    UPDATE payroll SET net_pay = net_pay + 1
     WHERE payroll_id = (SELECT MIN(payroll_id) FROM payroll
                          WHERE pay_period_month = 5 AND pay_period_year = 2026);
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('  (expected) Blocked: '||SQLERRM);
END;
/

/* ---- 7. Trigger test: audit log on status change --------------------------
   NOTE: deliberately NOT committed, so the rollback below reverts the demo
   change and keeps the sample data intact (status stays ACTIVE).        */
UPDATE employees SET status = 'INACTIVE' WHERE employee_id = 6;

PROMPT  >> Audit log after toggling emp 6 to INACTIVE:
SELECT change_date, operation, record_id, old_value, new_value
  FROM audit_log WHERE record_id = '6' ORDER BY change_date DESC FETCH FIRST 3 ROWS ONLY;

ROLLBACK;  -- revert the demo change; audit_log rows persist (autonomous-free)

/* ---- 8. Headcount summary via package function ---------------------------*/
PROMPT  >> Paid headcount for May 2026:
SELECT payroll_pkg.summary_headcount(5, 2026) AS paid_employees FROM dual;

/* ---- 9. Final payroll table snapshot --------------------------------------*/
PROMPT  >> Processed payroll snapshot:
COL emp_name FORMAT A20
SELECT e.first_name || ' ' || e.last_name                              AS emp_name,
       p.pay_period_month || '-' || p.pay_period_year                  AS period,
       p.days_present, p.gross_pay, p.net_pay, p.status
  FROM employees e JOIN payroll p ON e.employee_id = p.employee_id
 ORDER BY p.net_pay DESC;

PROMPT  ############################################################
PROMPT  #                   DEMO COMPLETE                          #
PROMPT  ############################################################
