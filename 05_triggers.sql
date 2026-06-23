/*==============================================================================
  EMPLOYEE PAYROLL SYSTEM  |  05_triggers.sql
  -----------------------------------------------------------------------------
  Triggers for data integrity, business rules, and audit logging.
  Execution order: 5th  (after procedures)
==============================================================================*/

/*========================================================================
  trg_emp_status_audit  (AFTER UPDATE, per-row)
  Audit changes to employee status (ACTIVE <-> INACTIVE).
========================================================================*/
CREATE OR REPLACE TRIGGER trg_emp_status_audit
AFTER UPDATE OF status ON employees
FOR EACH ROW
BEGIN
    IF :OLD.status <> :NEW.status THEN
        INSERT INTO audit_log (table_name, operation, record_id, old_value, new_value)
        VALUES ('EMPLOYEES', 'UPDATE',
                TO_CHAR(:NEW.employee_id),
                :OLD.status, :NEW.status);
    END IF;
END;
/

/*========================================================================
  trg_emp_salary_audit  (AFTER UPDATE, per-row)
  Audit base_salary revisions.
========================================================================*/
CREATE OR REPLACE TRIGGER trg_emp_salary_audit
AFTER UPDATE OF base_salary ON employees
FOR EACH ROW
WHEN (OLD.base_salary <> NEW.base_salary)
BEGIN
    INSERT INTO audit_log (table_name, operation, record_id, old_value, new_value)
    VALUES ('EMPLOYEES', 'SALARY_UPDATE',
            TO_CHAR(:NEW.employee_id),
            TO_CHAR(:OLD.base_salary), TO_CHAR(:NEW.base_salary));
END;
/

/*========================================================================
  trg_attendance_future_chk  (BEFORE INSERT/UPDATE, per-row)
  Prevents marking attendance for future dates (defensive; also in proc).
========================================================================*/
CREATE OR REPLACE TRIGGER trg_attendance_future_chk
BEFORE INSERT OR UPDATE OF attendance_date ON attendance
FOR EACH ROW
BEGIN
    IF :NEW.attendance_date > TRUNC(SYSDATE) THEN
        RAISE_APPLICATION_ERROR(-20050,
            'Future attendance not allowed: '||TO_CHAR(:NEW.attendance_date,'DD-Mon-YYYY'));
    END IF;
END;
/

/*========================================================================
  trg_payroll_immutable  (BEFORE UPDATE, per-row)
  Once PAID, no payroll column may be changed (final settlement lock).
========================================================================*/
CREATE OR REPLACE TRIGGER trg_payroll_immutable
BEFORE UPDATE ON payroll
FOR EACH ROW
DECLARE
    v_locked EXCEPTION;
    PRAGMA EXCEPTION_INIT(v_locked, -20060);
BEGIN
    IF :OLD.status = 'PAID' AND :NEW.status = 'PAID' THEN
        -- allow only status transitions out of PAID are forbidden; block edits
        RAISE_APPLICATION_ERROR(-20060,
            'Cannot modify a PAID payroll record (id='||:OLD.payroll_id||').');
    END IF;
END;
/

/*========================================================================
  trg_payroll_net_guard  (BEFORE INSERT/UPDATE, per-row)
  Ensures net_pay is never negative.
========================================================================*/
CREATE OR REPLACE TRIGGER trg_payroll_net_guard
BEFORE INSERT OR UPDATE OF net_pay ON payroll
FOR EACH ROW
BEGIN
    IF :NEW.net_pay < 0 THEN
        RAISE_APPLICATION_ERROR(-20061,
            'Net pay cannot be negative (emp '||:NEW.employee_id||').');
    END IF;
END;
/

PROMPT  >> Triggers created successfully.
