/** Self-employed customers: income is volatile, so the business must have a minimum vintage. */
public with sharing class SelfEmployedEligibilityEvaluator extends BaseEligibilityEvaluator {

    public SelfEmployedEligibilityEvaluator(Loan_Eligibility_Rule__mdt rule) {
        super(rule);
    }

    protected override void applySegmentRules(Loan_Application__c app, Applicant__c applicant, EligibilityResult result) {
        Decimal years = applicant.Years_In_Business__c;
        if (years == null || years < rule.Min_Years_In_Business__c) {
            result.fail('Insufficient Income', 'Business vintage ' + (years == null ? 0 : years)
                + ' years is below the required ' + rule.Min_Years_In_Business__c + ' years');
        }
    }
}
