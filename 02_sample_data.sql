/*==============================================================================
  EMPLOYEE PAYROLL SYSTEM  |  02_sample_data.sql
  -----------------------------------------------------------------------------
  Seeds reference + transactional sample data.
  Execution order: 2nd  (after 01_schema.sql)
==============================================================================*/

SET DEFINE OFF;

/* ----------------------------------------------------------------- SALARY GRADES */
INSERT INTO salary_grade (grade_id, grade_name, min_salary, max_salary, hra_pct, da_pct, pf_pct, tax_pct)
VALUES (1, 'JUNIOR',   20000,  40000, 20, 10, 12, 5);
INSERT INTO salary_grade (grade_id, grade_name, min_salary, max_salary, hra_pct, da_pct, pf_pct, tax_pct)
VALUES (2, 'MID',      40000,  80000, 25, 15, 12, 10);
INSERT INTO salary_grade (grade_id, grade_name, min_salary, max_salary, hra_pct, da_pct, pf_pct, tax_pct)
VALUES (3, 'SENIOR',   80000, 150000, 30, 20, 12, 15);
INSERT INTO salary_grade (grade_id, grade_name, min_salary, max_salary, hra_pct, da_pct, pf_pct, tax_pct)
VALUES (4, 'LEAD',    150000, 300000, 35, 25, 12, 20);

/* ----------------------------------------------------------------- DEPARTMENTS  */
INSERT INTO departments (department_id, department_name, location) VALUES (10, 'ENGINEERING', 'Bangalore');
INSERT INTO departments (department_id, department_name, location) VALUES (20, 'HUMAN RESOURCES','Hyderabad');
INSERT INTO departments (department_id, department_name, location) VALUES (30, 'FINANCE',     'Mumbai');
INSERT INTO departments (department_id, department_name, location) VALUES (40, 'MARKETING',   'Bangalore');

/* ----------------------------------------------------------------- EMPLOYEES   */
INSERT INTO employees (first_name, last_name, email, phone, hire_date, job_title, department_id, grade_id, base_salary)
VALUES ('Aarav',  'Sharma',  'aarav.sharma@payroll.com',  '9810000001', DATE '2023-04-01', 'Software Engineer',     10, 1, 35000);
INSERT INTO employees (first_name, last_name, email, phone, hire_date, job_title, department_id, grade_id, base_salary)
VALUES ('Diya',   'Patel',   'diya.patel@payroll.com',    '9810000002', DATE '2022-06-15', 'HR Analyst',            20, 1, 32000);
INSERT INTO employees (first_name, last_name, email, phone, hire_date, job_title, department_id, grade_id, base_salary)
VALUES ('Vihaan', 'Verma',   'vihaan.verma@payroll.com',  '9810000003', DATE '2021-01-20', 'Senior Engineer',       10, 2, 65000);
INSERT INTO employees (first_name, last_name, email, phone, hire_date, job_title, department_id, grade_id, base_salary)
VALUES ('Ananya', 'Reddy',   'ananya.reddy@payroll.com',  '9810000004', DATE '2024-03-10', 'Accountant',            30, 2, 55000);
INSERT INTO employees (first_name, last_name, email, phone, hire_date, job_title, department_id, grade_id, base_salary)
VALUES ('Arjun',  'Mehta',   'arjun.mehta@payroll.com',   '9810000005', DATE '2020-09-05', 'Engineering Lead',      10, 4, 180000);
INSERT INTO employees (first_name, last_name, email, phone, hire_date, job_title, department_id, grade_id, base_salary)
VALUES ('Isha',   'Iyer',    'isha.iyer@payroll.com',     '9810000006', DATE '2023-11-22', 'Marketing Specialist',  40, 1, 38000);

/* Assign department managers (self-referencing FK now valid) */
UPDATE departments SET manager_id = 5 WHERE department_id = 10;  -- Arjun leads Engineering
UPDATE departments SET manager_id = 2 WHERE department_id = 20;  -- Diya leads HR
UPDATE departments SET manager_id = 4 WHERE department_id = 30;  -- Ananya leads Finance
UPDATE departments SET manager_id = 6 WHERE department_id = 40;  -- Isha leads Marketing

/* ----------------------------------------------------------------- ATTENDANCE  */
/* Generated for MAY 2026 (22 working days assumed). Each employee gets a
   realistic distribution of PRESENT / LEAVE / HALF_DAY / ABSENT.            */
DECLARE
    v_date   DATE;
    v_emp    NUMBER;
    v_sts    VARCHAR2(10);
    v_sts_id NUMBER;
BEGIN
    FOR d IN 1..31 LOOP
        v_date := TO_DATE('2026-05-' || LPAD(d,2,'0'), 'YYYY-MM-DD');
        -- skip weekends (Sat=7, Sun=1 in NLS_DATE_LANGUAGE=AMERICAN)
        IF TO_CHAR(v_date,'DY','NLS_DATE_LANGUAGE=AMERICAN') IN ('SAT','SUN') THEN
            CONTINUE;
        END IF;

        FOR r IN (SELECT employee_id FROM employees WHERE status = 'ACTIVE') LOOP
            v_sts_id := MOD(d + r.employee_id, 10);  -- pseudo-random but deterministic
            CASE
                WHEN v_sts_id IN (0,9)      THEN v_sts := 'LEAVE';
                WHEN v_sts_id = 5           THEN v_sts := 'HALF_DAY';
                WHEN v_sts_id = 1           THEN v_sts := 'ABSENT';
                ELSE                              v_sts := 'PRESENT';
            END CASE;

            INSERT INTO attendance (employee_id, attendance_date, status, in_time, out_time, hours_worked)
            VALUES (
                r.employee_id, v_date, v_sts,
                CASE WHEN v_sts IN ('PRESENT','HALF_DAY') THEN
                    TO_TIMESTAMP('09:00','HH24:MI') ELSE NULL END,
                CASE WHEN v_sts = 'PRESENT' THEN
                    TO_TIMESTAMP('18:00','HH24:MI')
                     WHEN v_sts = 'HALF_DAY' THEN
                    TO_TIMESTAMP('13:00','HH24:MI') ELSE NULL END,
                CASE v_sts WHEN 'PRESENT' THEN 9 WHEN 'HALF_DAY' THEN 4 ELSE 0 END
            );
        END LOOP;
    END LOOP;
END;
/

COMMIT;
PROMPT  >> Sample data loaded successfully.
