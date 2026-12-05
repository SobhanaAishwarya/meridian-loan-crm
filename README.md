# Meridian Loan CRM: Personal Loan Origination on Salesforce

A Salesforce solution for **Meridian National Bank** (fictional) that takes a personal loan from walk-in enquiry to disbursement: one record per application, automatic eligibility scoring, document checklists, two-level approvals, SLA escalation and branch analytics.

## The business problem

Personal loans at the bank were run on email, Excel and paper files:

| Pain point | Impact |
|---|---|
| 7-15 day approval time, no status visibility | Customers leave for fintech apps that approve in hours |
| Officers approving above their authority, or missing policy rules | Credit losses and audit findings |
| Missing KYC and income documents chased by phone | Applications silently stall |
| No pipeline, turnaround or rejection data | Management cannot see where business is lost |

## The solution

| Capability | How it is built |
|---|---|
| Single application record moving Draft → Documents Pending → Under Review → Approved/Rejected → Disbursed | `Loan_Application__c`, Path with stage guidance |
| Automatic eligibility (credit score, EMI-to-income, income, age, business vintage) | Apex trigger + strategy classes; thresholds in Custom Metadata (`Loan_Eligibility_Rule__mdt`) |
| Rate locked at application time | Trigger copies the product rate onto the application |
| Segment-specific document checklist | Record-triggered flow (after save) |
| Document verification date | Before-save flow |
| Delegated credit authority | Approval process: Credit Officer, plus Branch Manager above 10 lakh |
| Day-3 / day-5 document reminders | Scheduled flow |
| Day-7 SLA escalation | Batch + Schedulable Apex (`StaleApplicationBatch`) |
| Walk-in enquiry in two screens, no duplicate customers | Screen flow `Quick_Loan_Enquiry` |
| EMI and affordability modelling with the customer | LWC `emiCalculator` + `EmiCalculatorController` |
| Need-to-know access | Private OWD, role hierarchy, permission sets/PSG, FLS, criteria and owner sharing rules |
| Branch analytics | 2 custom report types, 6 reports, dynamic dashboard |

## Data model

```
Loan_Product__c 1───* Loan_Application__c *───1 Applicant__c   (lookups)
                         │ 1                        │ 1
                         * (master-detail)          * (master-detail)
                  Loan_Document__c          Loan_Party__c  (junction: co-applicants / guarantors)
                                                 * ── 1 Loan_Application__c (master-detail)
```

## Project structure

```
force-app/main/default/
  objects/            5 custom objects, custom setting, custom metadata type, validation rules, record types
  classes/            Apex (eligibility engine, trigger handler, batch, LWC controller) + test classes
  triggers/           LoanApplicationTrigger (one trigger per object, logic in handler)
  lwc/emiCalculator/  Lightning Web Component
  flows/              4 flows (record-triggered after/before save, scheduled, screen)
  approvalProcesses/  Loan_Approval  (+ workflows/ for its field updates)
  permissionsets/     Loan_Sales_Agent, Credit_Officer, Risk_Analyst, Loan_Product_Manager, Loan_CRM_Admin
  permissionsetgroups/Branch_Manager
  roles/ queues/ sharingRules/
  reportTypes/ reports/ dashboards/ pathAssistants/
scripts/apex/         demo users, demo data, job scheduling
```

## Deploy to a new org

```bash
sf org login web --alias myorg
sf project deploy start --source-dir force-app --target-org myorg --test-level RunLocalTests
sf org assign permset --name Loan_CRM_Admin --target-org myorg
sf apex run --file scripts/apex/01_create_demo_users.apex --target-org myorg
sf apex run --file scripts/apex/02_load_demo_data.apex --target-org myorg
sf apex run --file scripts/apex/03_schedule_jobs.apex --target-org myorg
```

## Tests

41 Apex tests: positive, negative, bulk (200 records), `System.runAs` security tests and a missing-policy test.
Every project class is covered at 98-100%.

```bash
sf apex run test --target-org myorg --test-level RunLocalTests --code-coverage --result-format human
```

## Key design decisions

- **Apex vs Flow:** flows handle record creation, field stamping, reminders and the guided screen; Apex handles the eligibility engine (EMI maths, polymorphic per-segment policy, metadata-driven thresholds, blocking errors) and high-volume nightly escalation.
- **No hard-coding:** credit policy lives in Custom Metadata; a hierarchy Custom Setting (`Automation_Settings__c`) switches off triggers, validation rules and flows during data migration.
- **Platform limitation handled:** criteria-based sharing rules cannot filter on Currency fields, so the trigger maintains `High_Value_Loan__c`, which drives both the Risk sharing rule and reporting.
