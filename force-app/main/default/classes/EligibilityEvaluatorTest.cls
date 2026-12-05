/** Unit tests for the eligibility policies (no DML needed: evaluators work on in-memory records). */
@IsTest
private class EligibilityEvaluatorTest {

    private static Applicant__c applicant(Decimal income, Decimal score, Decimal age, String employer, Decimal years) {
        // Age__c is a formula, so build the record through JSON to set it in memory.
        Map<String, Object> m = new Map<String, Object>{
            'Monthly_Income__c' => income, 'Credit_Score__c' => score, 'Age__c' => age,
            'Employer_Name__c' => employer, 'Years_In_Business__c' => years
        };
        return (Applicant__c) JSON.deserialize(JSON.serialize(m), Applicant__c.class);
    }

    private static Loan_Application__c app(Integer tenure) {
        return new Loan_Application__c(Loan_Amount__c = 500000, Tenure_Months__c = tenure, Interest_Rate__c = 11);
    }

    private static EligibilityResult run(String segment, Applicant__c a, Loan_Application__c la) {
        Decimal emi = EmiCalculator.calculateEmi(la.Loan_Amount__c, la.Interest_Rate__c, la.Tenure_Months__c);
        return EligibilityEvaluatorFactory.forSegment(segment).evaluate(la, a, emi);
    }

    @IsTest
    static void strongSalariedApplicantIsEligible() {
        EligibilityResult r = run('Salaried', applicant(100000, 800, 30, 'TCS', null), app(36));
        Assert.areEqual(EligibilityResult.ELIGIBLE, r.status, r.notesAsText());
        Assert.areEqual(100, r.score);
    }

    @IsTest
    static void lowCreditScoreIsNotEligible() {
        EligibilityResult r = run('Salaried', applicant(100000, 600, 30, 'TCS', null), app(36));
        Assert.areEqual(EligibilityResult.NOT_ELIGIBLE, r.status);
        Assert.areEqual('Low Credit Score', r.primaryRejectionReason);
    }

    @IsTest
    static void reviewBandScoreGoesToManualReview() {
        EligibilityResult r = run('Salaried', applicant(100000, 700, 30, 'TCS', null), app(36));
        Assert.areEqual(EligibilityResult.MANUAL_REVIEW, r.status);
    }

    @IsTest
    static void missingCreditScoreAndEmployerNeedReview() {
        EligibilityResult r = run('Salaried', applicant(100000, null, 30, null, null), app(36));
        Assert.areEqual(EligibilityResult.MANUAL_REVIEW, r.status);
        Assert.isTrue(r.notesAsText().contains('Employer'), 'Missing employer should be noted');
    }

    @IsTest
    static void highEmiBurdenIsNotEligible() {
        EligibilityResult r = run('Salaried', applicant(30000, 800, 30, 'TCS', null), app(12));
        Assert.areEqual(EligibilityResult.NOT_ELIGIBLE, r.status);
        Assert.areEqual('High EMI Burden', r.primaryRejectionReason);
    }

    @IsTest
    static void moderateEmiBurdenScoresLower() {
        // EMI 16,370 on income 36,000 = 45%: within the 50% cap but above 37.5%
        EligibilityResult r = run('Salaried', applicant(36000, 800, 30, 'TCS', null), app(36));
        // 40 credit + 15 EMI + 10 income + 10 age = 75, below the 80 auto-approve mark
        Assert.areEqual(75, r.score, r.notesAsText());
        Assert.areEqual(EligibilityResult.MANUAL_REVIEW, r.status);
    }

    @IsTest
    static void lowIncomeIsNotEligible() {
        Loan_Application__c small = new Loan_Application__c(Loan_Amount__c = 50000, Tenure_Months__c = 36, Interest_Rate__c = 11);
        EligibilityResult r = run('Salaried', applicant(20000, 800, 30, 'TCS', null), small);
        Assert.areEqual('Insufficient Income', r.primaryRejectionReason);
    }

    @IsTest
    static void ageAtMaturityBeyondLimitIsNotEligible() {
        EligibilityResult r = run('Salaried', applicant(100000, 800, 58, 'TCS', null), app(60));
        Assert.areEqual('Age Criteria Not Met', r.primaryRejectionReason);
    }

    @IsTest
    static void underAgeAndMissingDataHandled() {
        EligibilityResult young = run('Salaried', applicant(100000, 800, 19, 'TCS', null), app(36));
        Assert.areEqual('Age Criteria Not Met', young.primaryRejectionReason);
        EligibilityResult noData = run('Salaried', applicant(null, 800, null, 'TCS', null), app(36));
        Assert.areEqual(EligibilityResult.MANUAL_REVIEW, noData.status);
    }

    @IsTest
    static void newBusinessIsNotEligibleForSelfEmployed() {
        EligibilityResult r = run('Self_Employed', applicant(150000, 800, 35, null, 1), app(36));
        Assert.areEqual(EligibilityResult.NOT_ELIGIBLE, r.status);
    }

    @IsTest
    static void establishedBusinessIsEligible() {
        EligibilityResult r = run('Self_Employed', applicant(150000, 800, 35, null, 6), app(36));
        Assert.areEqual(EligibilityResult.ELIGIBLE, r.status, r.notesAsText());
    }

    @IsTest
    static void blankSegmentDefaultsToSalaried() {
        Assert.isInstanceOfType(EligibilityEvaluatorFactory.forSegment(null), SalariedEligibilityEvaluator.class);
    }

    @IsTest
    static void missingPolicyThrowsFriendlyError() {
        EligibilityEvaluatorFactory.rules = new Map<String, Loan_Eligibility_Rule__mdt>();
        try {
            EligibilityEvaluatorFactory.forSegment('Pensioner');
            Assert.fail('Expected PolicyNotFoundException');
        } catch (EligibilityEvaluatorFactory.PolicyNotFoundException e) {
            Assert.isTrue(e.getMessage().contains('Pensioner'));
        }
    }
}
