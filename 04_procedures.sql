/*==============================================================================
  EMPLOYEE PAYROLL SYSTEM  |  04_procedures.sql
  -----------------------------------------------------------------------------
  Standalone stored procedures for master data & single-row payroll ops.
  Execution order: 4th  (after functions)
==============================================================================*/

/*========================================================================
  sp_add_employee
  Inserts an employee with validation & salary-grade range check.
========================================================================*/
CREATE OR REPLACE PROCEDURE sp_add_employee (
    p_first      VARCHAR2,
    p_last       VARCHAR2,
    p_email      VARCHAR2,
    p_phone      VARCHAR2,
    p_hire_date  DATE,
    p_job        VARCHAR2,
    p_dept_id    NUMBER,
    p_grade_id   NUMBER,
    p_salary     NUMBER
)
IS
    v_min NUMBER;
    v_max NUMBER;
BEGIN
    SELECT min_salary, max_salary INTO v_min, v_max
      FROM salary_grade WHERE grade_id = p_grade_id;

    IF p_salary NOT BETWEEN v_min AND v_max THEN
        RAISE_APPLICATION_ERROR(-20001,
            'Salary '||p_salary||' outside grade '||p_grade_id||
            ' range ['||v_min||' - '||v_max||']');
    END IF;

    INSERT INTO employees (first_name, last_name, email, phone,
                           hire_date, job_title, department_id, grade_id, base_salary)
    VALUES (p_first, p_last, LOWER(p_email), p_phone, p_hire_date,
            p_job, p_dept_id, p_grade_id, p_salary);

    DBMS_OUTPUT.PUT_LINE('>> Employee '||p_first||' '||p_last||' added.');
EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
        RAISE_APPLICATION_ERROR(-20002,'Email already exists: '||p_email);
    WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20003,'Invalid grade_id: '||p_grade_id);
END sp_add_employee;
/

/*========================================================================
  sp_mark_attendance
  Records a single day's attendance with time validation.
========================================================================*/
CREATE OR REPLACE PROCEDURE sp_mark_attendance (
    p_emp   NUMBER,
    p_date  DATE,
    p_sts   VARCHAR2,
    p_in    TIMESTAMP DEFAULT NULL,
    p_out   TIMESTAMP DEFAULT NULL
)
IS
    v_exists NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_exists FROM employees
     WHERE employee_id = p_emp AND status = 'ACTIVE';
    IF v_exists = 0 THEN
        RAISE_APPLICATION_ERROR(-20010,'No active employee '||p_emp);
    END IF;

    IF p_date > SYSDATE THEN
        RAISE_APPLICATION_ERROR(-20011,'Cannot mark attendance for a future date.');
    END IF;

    INSERT INTO attendance (employee_id, attendance_date, status, in_time, out_time, hours_worked)
    VALUES (p_emp, p_date, UPPER(p_sts), p_in, p_out,
            CASE WHEN p_in IS NOT NULL AND p_out IS NOT NULL
                 THEN (p_out - p_in) * 24 ELSE NULL END);

    DBMS_OUTPUT.PUT_LINE('>> Attendance marked for emp '||p_emp||' on '||TO_CHAR(p_date,'DD-Mon-YYYY'));
EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
        RAISE_APPLICATION_ERROR(-20012,'Attendance already recorded for emp '||p_emp||' on '||TO_CHAR(p_date,'DD-Mon-YYYY'));
END sp_mark_attendance;
/

/*========================================================================
  sp_process_employee_payroll
  Generates / upserts one employee's payroll row for a month.
  Idempotent: re-running recalculates unless already PAID.
========================================================================*/
CREATE OR REPLACE PROCEDURE sp_process_employee_payroll (
    p_emp   NUMBER,
    p_month NUMBER,
    p_year  NUMBER
)
IS
    v_row          payroll%ROWTYPE;
    v_already_paid NUMBER;
    v_present      NUMBER := fn_days_present(p_emp, p_month, p_year);
    v_working      NUMBER := fn_working_days(p_month, p_year);
    v_absent       NUMBER;
    v_basic        NUMBER;
    v_hra_pct      NUMBER;
    v_da_pct       NUMBER;
    v_pf_pct       NUMBER;
    v_tax_pct      NUMBER;
    v_hra          NUMBER;
    v_da           NUMBER;
    v_gross        NUMBER;
    v_pf           NUMBER;
    v_tax          NUMBER;
    v_ded          NUMBER;
    v_net          NUMBER;
BEGIN
    -- Guard: cannot alter a PAID payroll
    SELECT COUNT(*) INTO v_already_paid
      FROM payroll
     WHERE employee_id = p_emp
       AND pay_period_month = p_month
       AND pay_period_year  = p_year
       AND status = 'PAID';
    IF v_already_paid > 0 THEN
        DBMS_OUTPUT.PUT_LINE('>> Skip: payroll already PAID for emp '||p_emp);
        RETURN;
    END IF;

    IF v_working IS NULL OR v_working = 0 THEN
        RAISE_APPLICATION_ERROR(-20020,'No working days in period '||p_month||'/'||p_year);
    END IF;

    -- Fetch grade rates
    SELECT e.base_salary, g.hra_pct, g.da_pct, g.pf_pct, g.tax_pct
      INTO v_basic, v_hra_pct, v_da_pct, v_pf_pct, v_tax_pct
      FROM employees e JOIN salary_grade g ON e.grade_id = g.grade_id
     WHERE e.employee_id = p_emp;

    v_absent := v_working - v_present;
    IF v_absent < 0 THEN v_absent := 0; END IF;

    -- Prorated components
    v_hra   := ROUND(v_basic * v_hra_pct/100 * v_present/v_working, 2);
    v_da    := ROUND(v_basic * v_da_pct /100 * v_present/v_working, 2);
    v_basic := ROUND(v_basic * v_present/v_working, 2);   -- prorated basic
    v_gross := ROUND(v_basic + v_hra + v_da, 2);
    v_pf    := ROUND(v_basic * v_pf_pct/100, 2);
    v_tax   := ROUND(v_gross * v_tax_pct/100, 2);
    v_ded   := ROUND(v_pf + v_tax, 2);
    v_net   := ROUND(v_gross - v_ded, 2);

    MERGE INTO payroll p
    USING (SELECT p_emp AS employee_id FROM dual) src
       ON (p.employee_id = src.employee_id
           AND p.pay_period_month = p_month
           AND p.pay_period_year  = p_year)
    WHEN MATCHED THEN UPDATE SET
            days_present     = v_present,
            days_absent      = v_absent,
            basic_salary     = v_basic,
            hra              = v_hra,
            da               = v_da,
            gross_pay        = v_gross,
            pf               = v_pf,
            tax              = v_tax,
            total_deductions = v_ded,
            net_pay          = v_net,
            status           = 'PROCESSED',
            generated_on     = SYSDATE
    WHEN NOT MATCHED THEN INSERT
            (employee_id, pay_period_month, pay_period_year, days_present, days_absent,
             basic_salary, hra, da, gross_pay, pf, tax, total_deductions, net_pay, status)
        VALUES
            (p_emp, p_month, p_year, v_present, v_absent,
             v_basic, v_hra, v_da, v_gross, v_pf, v_tax, v_ded, v_net, 'PROCESSED');

    DBMS_OUTPUT.PUT_LINE('>> Payroll PROCESSED for emp '||p_emp||
                         ' | Net: '||TO_CHAR(v_net,'FM999,999,990.00'));
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20021,'Employee/grade not found: '||p_emp);
END sp_process_employee_payroll;
/

/*========================================================================
  sp_mark_paid
  Locks a payroll row as PAID (final settlement).
========================================================================*/
CREATE OR REPLACE PROCEDURE sp_mark_paid (
    p_payroll_id NUMBER
)
IS
    v_status payroll.status%TYPE;
BEGIN
    SELECT status INTO v_status FROM payroll WHERE payroll_id = p_payroll_id FOR UPDATE;
    IF v_status = 'PENDING' THEN
        RAISE_APPLICATION_ERROR(-20030,'Payroll not yet processed.');
    ELSIF v_status = 'PAID' THEN
        RAISE_APPLICATION_ERROR(-20031,'Payroll already marked PAID.');
    END IF;
    UPDATE payroll SET status = 'PAID', paid_on = SYSDATE
     WHERE payroll_id = p_payroll_id;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('>> Payroll '||p_payroll_id||' marked PAID.');
END sp_mark_paid;
/

PROMPT  >> Standalone procedures created successfully.
