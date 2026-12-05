/**
 * Business logic for Loan_Application__c. Bulk-safe: at most two SOQL queries per trigger batch,
 * whatever the number of records (tested with 200).
 *
 * Why Apex and not Flow here: the eligibility check needs EMI maths, segment-specific policies
 * (polymorphism) and metadata-driven thresholds, and must block a stage change with a clear error.
 */
public with sharing class LoanApplicationTriggerHandler {

    public static final String STAGE_DRAFT = 'Draft';
    public static final String STAGE_DOCS_PENDING = 'Documents Pending';
    public static final String STAGE_UNDER_REVIEW = 'Under Review';
    public static final String STAGE_APPROVED = 'Approved';
    public static final String STAGE_REJECTED = 'Rejected';
    /** Above this amount a loan exceeds the credit officer's authority (10 lakh). */
    public static final Decimal HIGH_VALUE_THRESHOLD = 1000000;

    // ---------------------------------------------------------------- before insert
    public static void beforeInsert(List<Loan_Application__c> newList) {
        Map<Id, Loan_Product__c> products = loadProducts(newList);
        for (Loan_Application__c app : newList) {
            app.Last_Stage_Change__c = Date.today();
            lockInterestRate(app, products);
            flagHighValue(app);
        }
        evaluateEligibility(newList);
    }

    /** Criteria-based sharing cannot filter on Currency fields, so the sharing rule uses this checkbox. */
    private static void flagHighValue(Loan_Application__c app) {
        app.High_Value_Loan__c = app.Loan_Amount__c != null && app.Loan_Amount__c > HIGH_VALUE_THRESHOLD;
    }

    // ---------------------------------------------------------------- before update
    public static void beforeUpdate(List<Loan_Application__c> newList, Map<Id, Loan_Application__c> oldMap) {
        List<Loan_Application__c> productChanged = new List<Loan_Application__c>();
        List<Loan_Application__c> toEvaluate = new List<Loan_Application__c>();

        for (Loan_Application__c app : newList) {
            Loan_Application__c old = oldMap.get(app.Id);
            flagHighValue(app);
            if (app.Loan_Product__c != old.Loan_Product__c) {
                productChanged.add(app);
            }
            Boolean termsChanged = app.Loan_Amount__c != old.Loan_Amount__c
                || app.Tenure_Months__c != old.Tenure_Months__c
                || app.Loan_Product__c != old.Loan_Product__c
                || app.Applicant__c != old.Applicant__c;
            Boolean enteringReview = app.Stage__c == STAGE_UNDER_REVIEW && old.Stage__c != STAGE_UNDER_REVIEW;
            if (termsChanged || enteringReview) {
                toEvaluate.add(app); // re-check: credit score may have been updated since the draft
            }
        }

        if (!productChanged.isEmpty()) {
            Map<Id, Loan_Product__c> products = loadProducts(productChanged);
            for (Loan_Application__c app : productChanged) {
                app.Interest_Rate__c = null;
                lockInterestRate(app, products);
            }
        }
        evaluateEligibility(toEvaluate);

        for (Loan_Application__c app : newList) {
            Loan_Application__c old = oldMap.get(app.Id);
            if (app.Stage__c == old.Stage__c) {
                continue;
            }
            app.Last_Stage_Change__c = Date.today();
            app.Is_Stale__c = false;

            if (app.Stage__c == STAGE_UNDER_REVIEW) {
                enforceReviewReadiness(app);
                app.Submitted_Date__c = Date.today();
            } else if (app.Stage__c == STAGE_APPROVED || app.Stage__c == STAGE_REJECTED) {
                app.Decision_Date__c = Date.today();
            }
        }
    }

    // ---------------------------------------------------------------- after update
    public static void afterUpdate(List<Loan_Application__c> newList, Map<Id, Loan_Application__c> oldMap) {
        List<Task> tasks = new List<Task>();
        for (Loan_Application__c app : newList) {
            Loan_Application__c old = oldMap.get(app.Id);
            Boolean ownerIsUser = String.valueOf(app.OwnerId).startsWith('005');
            if (app.Stage__c == old.Stage__c || !ownerIsUser) {
                continue;
            }
            // Recursion guard: the approval process's field update re-fires this trigger.
            if (app.Stage__c == STAGE_APPROVED && TriggerControl.firstRun('approvedTask', app.Id)) {
                tasks.add(newTask(app, 'Disburse loan ' + app.Name + ': collect signed agreement and NACH mandate', 'High', 2));
            } else if (app.Stage__c == STAGE_REJECTED && TriggerControl.firstRun('rejectedTask', app.Id)) {
                tasks.add(newTask(app, 'Send rejection letter for ' + app.Name + ' (' + app.Rejection_Reason__c + ')', 'Normal', 1));
            }
        }
        if (!tasks.isEmpty()) {
            insert tasks;
        }
    }

    // ---------------------------------------------------------------- helpers
    private static void enforceReviewReadiness(Loan_Application__c app) {
        if (app.Total_Documents__c == null || app.Total_Documents__c == 0
                || app.Verified_Documents__c != app.Total_Documents__c) {
            app.Stage__c.addError('All KYC and income documents must be Verified before sending to credit review ('
                + (app.Verified_Documents__c == null ? 0 : app.Verified_Documents__c) + ' of '
                + (app.Total_Documents__c == null ? 0 : app.Total_Documents__c) + ' verified).');
        } else if (app.Eligibility_Status__c == EligibilityResult.NOT_ELIGIBLE) {
            app.Stage__c.addError('This application is Not Eligible under credit policy. Change the loan terms or reject it. '
                + 'See Eligibility Notes for the reasons.');
        }
    }

    private static Map<Id, Loan_Product__c> loadProducts(List<Loan_Application__c> apps) {
        Set<Id> productIds = new Set<Id>();
        for (Loan_Application__c app : apps) {
            if (app.Loan_Product__c != null) {
                productIds.add(app.Loan_Product__c);
            }
        }
        if (productIds.isEmpty()) {
            return new Map<Id, Loan_Product__c>();
        }
        return new Map<Id, Loan_Product__c>([
            SELECT Id, Interest_Rate__c FROM Loan_Product__c WHERE Id IN :productIds
        ]);
    }

    /** The rate is frozen at application time so a later product repricing does not change an offer already made. */
    private static void lockInterestRate(Loan_Application__c app, Map<Id, Loan_Product__c> products) {
        if (app.Interest_Rate__c == null && products.containsKey(app.Loan_Product__c)) {
            app.Interest_Rate__c = products.get(app.Loan_Product__c).Interest_Rate__c;
        }
    }

    @TestVisible
    private static void evaluateEligibility(List<Loan_Application__c> apps) {
        if (apps.isEmpty()) {
            return;
        }
        Set<Id> applicantIds = new Set<Id>();
        for (Loan_Application__c app : apps) {
            if (app.Applicant__c != null) {
                applicantIds.add(app.Applicant__c);
            }
        }
        Map<Id, Applicant__c> applicants = new Map<Id, Applicant__c>([
            SELECT Id, Age__c, Monthly_Income__c, Credit_Score__c, Employer_Name__c,
                   Years_In_Business__c, RecordType.DeveloperName
            FROM Applicant__c
            WHERE Id IN :applicantIds
        ]);

        for (Loan_Application__c app : apps) {
            Applicant__c applicant = applicants.get(app.Applicant__c);
            if (applicant == null) {
                continue;
            }
            try {
                IEligibilityEvaluator evaluator = EligibilityEvaluatorFactory.forSegment(applicant.RecordType.DeveloperName);
                Decimal emi = EmiCalculator.calculateEmi(app.Loan_Amount__c, app.Interest_Rate__c, app.Tenure_Months__c);
                EligibilityResult result = evaluator.evaluate(app, applicant, emi);
                app.Eligibility_Score__c = result.score;
                app.Eligibility_Status__c = result.status;
                app.Eligibility_Notes__c = result.notesAsText();
            } catch (EligibilityEvaluatorFactory.PolicyNotFoundException e) {
                app.addError(e.getMessage());
            }
        }
    }

    private static Task newTask(Loan_Application__c app, String subject, String priority, Integer dueInDays) {
        return new Task(
            WhatId = app.Id,
            OwnerId = app.OwnerId,
            Subject = subject.left(255),
            Priority = priority,
            Status = 'Not Started',
            ActivityDate = Date.today().addDays(dueInDays)
        );
    }
}
