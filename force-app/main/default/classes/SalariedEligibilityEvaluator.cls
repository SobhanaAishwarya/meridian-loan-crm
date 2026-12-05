/** Salaried customers: income is verified by salary slips; employer must be recorded. */
public with sharing class SalariedEligibilityEvaluator extends BaseEligibilityEvaluator {

    public SalariedEligibilityEvaluator(Loan_Eligibility_Rule__mdt rule) {
        super(rule);
    }

    protected override void applySegmentRules(Loan_Application__c app, Applicant__c applicant, EligibilityResult result) {
        if (String.isBlank(applicant.Employer_Name__c)) {
            result.flagForReview('Employer name not captured, employment cannot be verified');
        }
    }
}
