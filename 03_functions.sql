/*==============================================================================
  EMPLOYEE PAYROLL SYSTEM  |  03_functions.sql
  -----------------------------------------------------------------------------
  Reusable scalar functions used by payroll calculations & reports.
  Execution order: 3rd  (after schema + data)
==============================================================================*/

/*========================================================================
  fn_working_days
  Returns the count of working days (Mon-Fri) in a given month/year.
========================================================================*/
CREATE OR REPLACE FUNCTION fn_working_days (p_month NUMBER, p_year NUMBER)
    RETURN NUMBER
IS
    v_days NUMBER := 0;
    v_d    DATE;
BEGIN
    v_d := TO_DATE('01-' || LPAD(p_month,2,'0') || '-' || p_year, 'DD-MM-YYYY');
    FOR i IN 0..31 LOOP
        EXIT WHEN TO_NUMBER(TO_CHAR(v_d + i, 'MM')) <> p_month;
        IF TO_CHAR(v_d + i,'DY','NLS_DATE_LANGUAGE=AMERICAN') NOT IN ('SAT','SUN') THEN
            v_days := v_days + 1;
        END IF;
    END LOOP;
    RETURN v_days;
EXCEPTION
    WHEN OTHERS THEN
        RETURN NULL;
END fn_working_days;
/

/*========================================================================
  fn_days_present
  Computes effective days present for an employee/month.
  HALF_DAY counts as 0.5; PRESENT = 1; others = 0.
========================================================================*/
CREATE OR REPLACE FUNCTION fn_days_present (p_emp NUMBER, p_month NUMBER, p_year NUMBER)
    RETURN NUMBER
IS
    v_total NUMBER;
BEGIN
    SELECT NVL(SUM(
                CASE status
                    WHEN 'PRESENT'  THEN 1
                    WHEN 'HALF_DAY' THEN 0.5
                    ELSE 0
                END), 0)
      INTO v_total
      FROM attendance
     WHERE employee_id = p_emp
       AND TO_CHAR(attendance_date,'MM') = LPAD(p_month,2,'0')
       AND TO_CHAR(attendance_date,'YYYY') = TO_CHAR(p_year);

    RETURN v_total;
EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN 0;
    WHEN OTHERS THEN RETURN NULL;
END fn_days_present;
/

/*========================================================================
  fn_gross_pay
  Gross = prorated basic + HRA + DA, based on attendance ratio.
========================================================================*/
CREATE OR REPLACE FUNCTION fn_gross_pay (p_emp NUMBER, p_month NUMBER, p_year NUMBER)
    RETURN NUMBER
IS
    v_basic   NUMBER(10,2);
    v_hra_pct NUMBER(5,2);
    v_da_pct  NUMBER(5,2);
    v_present NUMBER;
    v_total   NUMBER;
    v_gross   NUMBER(10,2);
BEGIN
    SELECT e.base_salary, g.hra_pct, g.da_pct
      INTO v_basic, v_hra_pct, v_da_pct
      FROM employees e
      JOIN salary_grade g ON e.grade_id = g.grade_id
     WHERE e.employee_id = p_emp;

    v_present := fn_days_present(p_emp, p_month, p_year);
    v_total   := fn_working_days(p_month, p_year);

    IF v_total IS NULL OR v_total = 0 THEN RETURN 0; END IF;

    v_gross := ROUND(
        ((v_basic * v_present / v_total)             -- prorated basic
       + (v_basic * v_hra_pct / 100 * v_present / v_total)  -- HRA
       + (v_basic * v_da_pct  / 100 * v_present / v_total)),2);  -- DA

    RETURN v_gross;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN NULL;
    WHEN OTHERS THEN
        RETURN NULL;
END fn_gross_pay;
/

/*========================================================================
  fn_total_deductions
  PF + Tax computed on prorated basic / gross.
========================================================================*/
CREATE OR REPLACE FUNCTION fn_total_deductions (p_emp NUMBER, p_month NUMBER, p_year NUMBER)
    RETURN NUMBER
IS
    v_pf_pct  NUMBER(5,2);
    v_tax_pct NUMBER(5,2);
    v_basic   NUMBER(10,2);
    v_present NUMBER;
    v_total   NUMBER;
    v_pf      NUMBER(10,2);
    v_tax     NUMBER(10,2);
    v_gross   NUMBER(10,2);
BEGIN
    SELECT e.base_salary, g.pf_pct, g.tax_pct
      INTO v_basic, v_pf_pct, v_tax_pct
      FROM employees e
      JOIN salary_grade g ON e.grade_id = g.grade_id
     WHERE e.employee_id = p_emp;

    v_present := fn_days_present(p_emp, p_month, p_year);
    v_total   := fn_working_days(p_month, p_year);
    IF v_total = 0 THEN RETURN 0; END IF;

    v_pf    := ROUND(v_basic * v_pf_pct  / 100 * v_present / v_total, 2);
    v_gross := fn_gross_pay(p_emp, p_month, p_year);
    v_tax   := ROUND(v_gross * v_tax_pct / 100, 2);

    RETURN v_pf + v_tax;
EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN NULL;
    WHEN OTHERS THEN RETURN NULL;
END fn_total_deductions;
/

/*========================================================================
  fn_net_pay
  Net = Gross - Deductions.
========================================================================*/
CREATE OR REPLACE FUNCTION fn_net_pay (p_emp NUMBER, p_month NUMBER, p_year NUMBER)
    RETURN NUMBER
IS
    v_gross NUMBER;
    v_ded   NUMBER;
BEGIN
    v_gross := fn_gross_pay(p_emp, p_month, p_year);
    v_ded   := fn_total_deductions(p_emp, p_month, p_year);
    IF v_gross IS NULL OR v_ded IS NULL THEN RETURN NULL; END IF;
    RETURN ROUND(v_gross - v_ded, 2);
END fn_net_pay;
/

PROMPT  >> Functions created successfully.
