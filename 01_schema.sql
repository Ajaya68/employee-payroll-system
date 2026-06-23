/*==============================================================================
  EMPLOYEE PAYROLL SYSTEM  |  01_schema.sql
  -----------------------------------------------------------------------------
  Creates the normalized database schema with referential integrity constraints.
  Execution order: 1st  (run before all other scripts)

  Tables:
    departments  -> department master (1NF/2NF)
    salary_grade -> earning & deduction rules per grade
    employees    -> employee master (FK -> departments)
    attendance   -> daily attendance (FK -> employees)
    payroll      -> monthly processed payroll (FK -> employees)
    audit_log    -> change tracking for triggers
==============================================================================*/

SET DEFINE OFF;
SET SERVEROUTPUT ON;

/* Drop in reverse dependency order to allow clean re-runs -------------------*/
BEGIN
    FOR t IN (SELECT table_name FROM user_tables) LOOP
        EXECUTE IMMEDIATE 'DROP TABLE ' || t.table_name || ' CASCADE CONSTRAINTS';
    END LOOP;
END;
/

/*==================================================================== DEPARTMENTS */
CREATE TABLE departments (
    department_id   NUMBER(5)       GENERATED ALWAYS AS IDENTITY
                                       (START WITH 10 INCREMENT BY 10) PRIMARY KEY,
    department_name VARCHAR2(50)    NOT NULL UNIQUE,
    location        VARCHAR2(60),
    manager_id      NUMBER(6),
    created_at      TIMESTAMP       DEFAULT SYSTIMESTAMP NOT NULL,
    CONSTRAINT dept_name_chk CHECK (department_name = UPPER(department_name))
);

COMMENT ON TABLE  departments           IS 'Master list of company departments.';
COMMENT ON COLUMN departments.manager_id IS 'Self-referencing FK added later (circular dependency).';

/*==================================================================== SALARY GRADES */
CREATE TABLE salary_grade (
    grade_id    NUMBER(3) PRIMARY KEY,
    grade_name  VARCHAR2(20) NOT NULL,
    min_salary  NUMBER(10,2) NOT NULL,
    max_salary  NUMBER(10,2) NOT NULL,
    hra_pct     NUMBER(5,2)  DEFAULT 20  NOT NULL,   -- House Rent Allowance %
    da_pct      NUMBER(5,2)  DEFAULT 10  NOT NULL,   -- Dearness Allowance %
    pf_pct      NUMBER(5,2)  DEFAULT 12  NOT NULL,   -- Provident Fund %
    tax_pct     NUMBER(5,2)  DEFAULT 5   NOT NULL,   -- Income Tax %
    CONSTRAINT grade_pct_chk  CHECK (hra_pct BETWEEN 0 AND 100
                                  AND da_pct  BETWEEN 0 AND 100
                                  AND pf_pct  BETWEEN 0 AND 100
                                  AND tax_pct BETWEEN 0 AND 100),
    CONSTRAINT grade_range_chk CHECK (min_salary > 0 AND max_salary >= min_salary)
);

COMMENT ON TABLE salary_grade IS 'Earning/deduction percentages per salary grade.';

/*==================================================================== EMPLOYEES */
CREATE TABLE employees (
    employee_id   NUMBER(6)     GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    first_name    VARCHAR2(40)  NOT NULL,
    last_name     VARCHAR2(40)  NOT NULL,
    email         VARCHAR2(80)  NOT NULL UNIQUE,
    phone         VARCHAR2(15),
    hire_date     DATE          DEFAULT SYSDATE NOT NULL,
    job_title     VARCHAR2(50)  NOT NULL,
    department_id NUMBER(5)     NOT NULL,
    grade_id      NUMBER(3)     NOT NULL,
    base_salary   NUMBER(10,2)  NOT NULL,
    status        VARCHAR2(10)  DEFAULT 'ACTIVE' NOT NULL,
    created_at    TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
    CONSTRAINT emp_status_chk   CHECK (status IN ('ACTIVE','INACTIVE')),
    CONSTRAINT emp_email_chk    CHECK (email = LOWER(email)),
    CONSTRAINT emp_salary_chk   CHECK (base_salary > 0),
    CONSTRAINT emp_dept_fk      FOREIGN KEY (department_id)
                                  REFERENCES departments(department_id),
    CONSTRAINT emp_grade_fk     FOREIGN KEY (grade_id)
                                  REFERENCES salary_grade(grade_id)
);

COMMENT ON TABLE employees IS 'Employee master with base salary and grade assignment.';

/* Self-referencing manager FK on departments (added after employees exists) */
ALTER TABLE departments
    ADD CONSTRAINT dept_mgr_fk FOREIGN KEY (manager_id)
        REFERENCES employees(employee_id) ON DELETE SET NULL;

/*==================================================================== ATTENDANCE */
CREATE TABLE attendance (
    attendance_id NUMBER(10)    GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    employee_id   NUMBER(6)     NOT NULL,
    attendance_date DATE        NOT NULL,
    status        VARCHAR2(10)  NOT NULL,
    in_time       TIMESTAMP,
    out_time      TIMESTAMP,
    hours_worked  NUMBER(4,2),
    remarks       VARCHAR2(100),
    recorded_at   TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
    CONSTRAINT att_status_chk  CHECK (status IN ('PRESENT','ABSENT','LEAVE','HALF_DAY')),
    CONSTRAINT att_hours_chk   CHECK (hours_worked IS NULL OR hours_worked BETWEEN 0 AND 24),
    CONSTRAINT att_emp_fk      FOREIGN KEY (employee_id)
                                  REFERENCES employees(employee_id) ON DELETE CASCADE,
    CONSTRAINT att_emp_date_uq UNIQUE (employee_id, attendance_date)
);

COMMENT ON TABLE attendance IS 'Daily attendance per employee (one row/day).';

/*==================================================================== PAYROLL */
CREATE TABLE payroll (
    payroll_id       NUMBER(10)    GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    employee_id      NUMBER(6)     NOT NULL,
    pay_period_month NUMBER(2)     NOT NULL,
    pay_period_year  NUMBER(4)     NOT NULL,
    days_present     NUMBER(2)     DEFAULT 0,
    days_absent      NUMBER(2)     DEFAULT 0,
    basic_salary     NUMBER(10,2)  NOT NULL,
    hra              NUMBER(10,2)  DEFAULT 0,
    da               NUMBER(10,2)  DEFAULT 0,
    gross_pay        NUMBER(10,2)  DEFAULT 0,
    pf               NUMBER(10,2)  DEFAULT 0,
    tax              NUMBER(10,2)  DEFAULT 0,
    total_deductions NUMBER(10,2)  DEFAULT 0,
    net_pay          NUMBER(10,2)  DEFAULT 0,
    status           VARCHAR2(10)  DEFAULT 'PENDING' NOT NULL,
    generated_on     DATE          DEFAULT SYSDATE,
    paid_on          DATE,
    CONSTRAINT pay_status_chk  CHECK (status IN ('PENDING','PROCESSED','PAID')),
    CONSTRAINT pay_period_chk CHECK (pay_period_month BETWEEN 1 AND 12
                                     AND pay_period_year BETWEEN 2000 AND 2100),
    CONSTRAINT pay_net_chk    CHECK (net_pay >= 0),
    CONSTRAINT pay_emp_fk     FOREIGN KEY (employee_id)
                                  REFERENCES employees(employee_id) ON DELETE CASCADE,
    CONSTRAINT pay_emp_period_uq UNIQUE (employee_id, pay_period_month, pay_period_year)
);

COMMENT ON TABLE payroll IS 'Processed monthly payroll (one row per employee per month).';

/*==================================================================== AUDIT LOG */
CREATE TABLE audit_log (
    log_id       NUMBER(12)    GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    table_name   VARCHAR2(40)  NOT NULL,
    operation    VARCHAR2(10)  NOT NULL,
    record_id    VARCHAR2(30),
    old_value    VARCHAR2(4000),
    new_value    VARCHAR2(4000),
    changed_by   VARCHAR2(60)  DEFAULT USER,
    change_date  TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL
);

COMMENT ON TABLE audit_log IS 'Generic change-audit trail populated by triggers.';

PROMPT  >> Schema created successfully.
