/*==============================================================================
  EMPLOYEE PAYROLL SYSTEM  |  06_payroll_pkg.sql
  -----------------------------------------------------------------------------
  PL/SQL PACKAGE  ->  payroll_pkg
  Advanced batch processing using explicit cursors, FORALL bulk binds,
  records/collections, and structured exception handling.

  Execution order: 6th  (after triggers)
==============================================================================*/

/*======================================================================== SPEC */
CREATE OR REPLACE PACKAGE payroll_pkg AS

    /* Custom exceptions */
    e_no_employees    EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_no_employees, -20100);
    e_invalid_period  EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_invalid_period, -20101);

    /* Collection types for batch settlement */
    TYPE t_num_tab IS TABLE OF NUMBER INDEX BY PLS_INTEGER;

    /*--------- Public subprograms ---------*/
    PROCEDURE generate_monthly_payroll (
        p_month  NUMBER,
        p_year   NUMBER,
        p_dept   NUMBER DEFAULT NULL     -- optional: only one department
    );

    PROCEDURE settle_batch_paid (
        p_month NUMBER,
        p_year  NUMBER
    );

    PROCEDURE reprocess_pending (
        p_month NUMBER,
        p_year  NUMBER
    );

    FUNCTION summary_headcount (p_month NUMBER, p_year NUMBER) RETURN NUMBER;

END payroll_pkg;
/

/*======================================================================== BODY */
CREATE OR REPLACE PACKAGE BODY payroll_pkg AS

    /*--------------------------------------------------------------------
      generate_monthly_payroll
      Batch-generates payroll for all ACTIVE employees using an explicit
      cursor + record. Re-running is idempotent (skips PAID rows).
    --------------------------------------------------------------------*/
    PROCEDURE generate_monthly_payroll (
        p_month  NUMBER,
        p_year   NUMBER,
        p_dept   NUMBER DEFAULT NULL
    )
    IS
        v_working      NUMBER;
        v_processed    NUMBER := 0;
        v_skipped      NUMBER := 0;
        v_errors       NUMBER := 0;

        -- Explicit cursor over eligible employees
        CURSOR c_emp IS
            SELECT e.employee_id, e.base_salary, e.grade_id,
                   g.hra_pct, g.da_pct, g.pf_pct, g.tax_pct
              FROM employees e
              JOIN salary_grade g ON e.grade_id = g.grade_id
             WHERE e.status = 'ACTIVE'
               AND (p_dept IS NULL OR e.department_id = p_dept)
             ORDER BY e.employee_id;

        r_emp           c_emp%ROWTYPE;
        v_present       NUMBER;
        v_absent        NUMBER;
        v_basic         NUMBER;
        v_hra           NUMBER;
        v_da            NUMBER;
        v_gross         NUMBER;
        v_pf            NUMBER;
        v_tax           NUMBER;
        v_ded           NUMBER;
        v_net           NUMBER;
    BEGIN
        IF p_month NOT BETWEEN 1 AND 12 THEN RAISE e_invalid_period; END IF;

        v_working := fn_working_days(p_month, p_year);
        IF v_working IS NULL OR v_working = 0 THEN RAISE e_invalid_period; END IF;

        DBMS_OUTPUT.PUT_LINE('----------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE(' Monthly Payroll Batch  |  '||p_month||'/'||p_year||
                             '  (working days: '||v_working||')');
        DBMS_OUTPUT.PUT_LINE('----------------------------------------------------');

        OPEN c_emp;
        LOOP
            FETCH c_emp INTO r_emp;
            EXIT WHEN c_emp%NOTFOUND;

            BEGIN  -- inner block isolates errors per employee
                -- skip if already settled as PAID
                BEGIN
                    SELECT 1 INTO v_skipped
                      FROM payroll
                     WHERE employee_id = r_emp.employee_id
                       AND pay_period_month = p_month
                       AND pay_period_year  = p_year
                       AND status = 'PAID'
                       AND ROWNUM = 1;
                    DBMS_OUTPUT.PUT_LINE('  [SKIP ] emp '||RPAD(r_emp.employee_id,6)||
                                         ' already PAID');
                    v_skipped := 0;
                    CONTINUE;
                EXCEPTION
                    WHEN NO_DATA_FOUND THEN NULL; -- proceed to generate
                END;

                v_present := fn_days_present(r_emp.employee_id, p_month, p_year);
                v_absent  := v_working - v_present;
                IF v_absent < 0 THEN v_absent := 0; END IF;

                v_basic := ROUND(r_emp.base_salary * v_present/v_working, 2);
                v_hra   := ROUND(r_emp.base_salary * r_emp.hra_pct/100 * v_present/v_working, 2);
                v_da    := ROUND(r_emp.base_salary * r_emp.da_pct /100 * v_present/v_working, 2);
                v_gross := ROUND(v_basic + v_hra + v_da, 2);
                v_pf    := ROUND(v_basic * r_emp.pf_pct/100, 2);
                v_tax   := ROUND(v_gross * r_emp.tax_pct/100, 2);
                v_ded   := ROUND(v_pf + v_tax, 2);
                v_net   := ROUND(v_gross - v_ded, 2);

                MERGE INTO payroll p
                USING (SELECT r_emp.employee_id AS employee_id FROM dual) src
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
                        (employee_id, pay_period_month, pay_period_year,
                         days_present, days_absent, basic_salary, hra, da,
                         gross_pay, pf, tax, total_deductions, net_pay, status)
                    VALUES
                        (r_emp.employee_id, p_month, p_year,
                         v_present, v_absent, v_basic, v_hra, v_da,
                         v_gross, v_pf, v_tax, v_ded, v_net, 'PROCESSED');

                DBMS_OUTPUT.PUT_LINE('  [OK   ] emp '||RPAD(r_emp.employee_id,6)||
                                     ' present='||RPAD(v_present,5)||
                                     ' net='||TO_CHAR(v_net,'FM999,999,990.00'));
                v_processed := v_processed + 1;

            EXCEPTION
                WHEN OTHERS THEN
                    v_errors := v_errors + 1;
                    DBMS_OUTPUT.PUT_LINE('  [ERROR] emp '||r_emp.employee_id||
                                         ' -> '||SQLERRM);
            END;
        END LOOP;
        CLOSE c_emp;

        DBMS_OUTPUT.PUT_LINE('----------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE(' Batch complete: '||v_processed||' processed, '||
                             v_errors||' errors.');
        DBMS_OUTPUT.PUT_LINE('----------------------------------------------------');

        IF v_processed = 0 AND v_errors = 0 THEN RAISE e_no_employees; END IF;

    EXCEPTION
        WHEN e_invalid_period THEN
            DBMS_OUTPUT.PUT_LINE('!! Invalid period '||p_month||'/'||p_year);
            IF c_emp%ISOPEN THEN CLOSE c_emp; END IF;
            RAISE;
        WHEN e_no_employees THEN
            DBMS_OUTPUT.PUT_LINE('!! No eligible employees found.');
            IF c_emp%ISOPEN THEN CLOSE c_emp; END IF;
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('!! Unexpected: '||SQLERRM);
            IF c_emp%ISOPEN THEN CLOSE c_emp; END IF;
            RAISE;
    END generate_monthly_payroll;

    /*--------------------------------------------------------------------
      settle_batch_paid
      Marks all PROCESSED rows of a period as PAID in one bulk pass using
      FORALL over a collection.
    --------------------------------------------------------------------*/
    PROCEDURE settle_batch_paid (
        p_month NUMBER,
        p_year  NUMBER
    )
    IS
        v_ids   t_num_tab;
        v_count NUMBER := 0;
    BEGIN
        SELECT payroll_id BULK COLLECT INTO v_ids
          FROM payroll
         WHERE pay_period_month = p_month
           AND pay_period_year  = p_year
           AND status = 'PROCESSED';

        IF v_ids.COUNT = 0 THEN
            DBMS_OUTPUT.PUT_LINE('>> Nothing to settle for '||p_month||'/'||p_year);
            RETURN;
        END IF;

        -- Trigger trg_payroll_immutable guards against re-paying PAID rows
        FORALL i IN 1..v_ids.COUNT SAVE EXCEPTIONS
            UPDATE payroll
               SET status = 'PAID', paid_on = SYSDATE
             WHERE payroll_id = v_ids(i);

        DBMS_OUTPUT.PUT_LINE('>> Settled '||v_ids.COUNT||' payroll rows to PAID.');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('!! Batch settle errors: '||SQLERRM);
            RAISE;
    END settle_batch_paid;

    /*--------------------------------------------------------------------
      reprocess_pending
      Finds PENDING rows and re-runs single-employee processing.
    --------------------------------------------------------------------*/
    PROCEDURE reprocess_pending (
        p_month NUMBER,
        p_year  NUMBER
    )
    IS
        CURSOR c_pend IS
            SELECT employee_id FROM payroll
             WHERE pay_period_month = p_month
               AND pay_period_year  = p_year
               AND status = 'PENDING';
        v_n NUMBER := 0;
    BEGIN
        FOR r IN c_pend LOOP
            sp_process_employee_payroll(r.employee_id, p_month, p_year);
            v_n := v_n + 1;
        END LOOP;
        DBMS_OUTPUT.PUT_LINE('>> Reprocessed '||v_n||' pending rows.');
    END reprocess_pending;

    /*--------------------------------------------------------------------
      summary_headcount
      Returns how many employees were paid in a period.
    --------------------------------------------------------------------*/
    FUNCTION summary_headcount (p_month NUMBER, p_year NUMBER) RETURN NUMBER
    IS
        v_n NUMBER;
    BEGIN
        SELECT COUNT(*) INTO v_n
          FROM payroll
         WHERE pay_period_month = p_month
           AND pay_period_year  = p_year
           AND status = 'PAID';
        RETURN v_n;
    END summary_headcount;

END payroll_pkg;
/

PROMPT  >> Package payroll_pkg created successfully.
