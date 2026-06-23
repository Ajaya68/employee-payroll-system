# Employee Payroll System — Oracle SQL & PL/SQL

> Academic project · **Database Developer** · Oracle SQL / PL/SQL · Apr–May 2026

A normalized, end-to-end payroll database that computes monthly salaries from
attendance, applies grade-based earning/deduction rules, and exposes batch
processing, audit logging, and analytic reports.

---

## ✨ Features

| Area | What's included |
|------|-----------------|
| **Schema** | 6 normalized tables, PK/FK constraints, CHECK rules, UNIQUE keys, identity columns |
| **Logic** | 5 stored **functions** (working days, gross, deductions, net pay, days present) |
| **Procedures** | `sp_add_employee`, `sp_mark_attendance`, `sp_process_employee_payroll`, `sp_mark_paid` |
| **Triggers** | Future-date guard, PAID-row immutability, net-pay guard, status & salary audit |
| **Package** | `payroll_pkg` — cursor-driven batch generation, `FORALL` bulk settlement, reprocess-pending, summary function |
| **Reports** | 7 queries: payslip, dept summary, top earners (RANK), shortfall detection, company expense, grade distribution, audit trail |
| **Robustness** | Idempotent MERGE processing, per-row exception isolation, custom exceptions |

---

## 🧱 Schema (ER overview)

```
departments 1───∞ employees ∞───1 salary_grade
                 │
                 ├───∞ attendance   (daily, 1 row/emp/day)
                 └───∞ payroll      (monthly, 1 row/emp/month)

audit_log  (generic change trail written by triggers)
```

**Normalization:** every non-key attribute depends only on the whole key (3NF).
Earning/deduction percentages live in `salary_grade` (not duplicated per employee).

---

## 💰 Payroll calculation

For an employee in month *M / year Y*:

```
working_days  = Mon–Fri count in the month
days_present  = Σ (PRESENT=1, HALF_DAY=0.5, else 0)
ratio         = days_present / working_days

basic (prorated) = base_salary × ratio
hra              = base_salary × hra_pct% × ratio
da               = base_salary × da_pct% × ratio
gross            = basic + hra + da
pf               = basic × pf_pct%
tax              = gross  × tax_pct%
deductions       = pf + tax
net              = gross − deductions
```

Percentages come from the employee's `salary_grade`.

---

## 📁 Project structure

```
payroll-system/
├── run_all.sql          # master runner — executes everything in order
├── 01_schema.sql        # tables + constraints
├── 02_sample_data.sql   # seed data (4 grades, 4 depts, 6 emps, ~130 attendance rows)
├── 03_functions.sql     # scalar calculation functions
├── 04_procedures.sql    # standalone stored procedures
├── 05_triggers.sql      # integrity + audit triggers
├── 06_payroll_pkg.sql   # PL/SQL package (cursor + bulk batch processing)
├── 07_reports.sql       # 7 analytic report queries
└── 08_demo.sql          # end-to-end smoke test
```

---

## 🚀 How to run

Requires Oracle 12c+ (uses `GENERATED ALWAYS AS IDENTITY`) and SQL\*Plus / SQLcl.

```sql
-- from the project folder
SQL> @run_all.sql
```

Or run files individually in numeric order. The demo (`08_demo.sql`) processes
**May 2026** payroll for the seeded employees.

---

## 🔍 Concepts demonstrated

- **Normalization** (1NF → 3NF), surrogate keys via `IDENTITY`
- **Constraints**: `PRIMARY KEY`, `FOREIGN KEY ... ON DELETE`, `CHECK`, `UNIQUE`, self-referencing FK
- **Joins**: inner, self, multi-table
- **Subqueries**: correlated, scalar, `EXISTS`, inline views
- **Analytic functions**: `RANK() OVER (...)`
- **PL/SQL**: procedures, functions, **explicit cursors**, `%ROWTYPE`, collections, `FORALL ... SAVE EXCEPTIONS`, `MERGE`
- **Exception handling**: custom exceptions with `PRAGMA EXCEPTION_INIT`, `RAISE_APPLICATION_ERROR`, per-row isolation
- **Triggers**: BEFORE/AFTER, statement & row-level, mutation guards, audit capture
