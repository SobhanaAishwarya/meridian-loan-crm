/**
 * Returns the right evaluator for an applicant's record type, loaded with that segment's policy
 * from custom metadata. getAll() on custom metadata does not consume SOQL queries.
 */
public with sharing class EligibilityEvaluatorFactory {

    public class PolicyNotFoundException extends Exception {}

    @TestVisible
    private static Map<String, Loan_Eligibility_Rule__mdt> rules = Loan_Eligibility_Rule__mdt.getAll();

    public static IEligibilityEvaluator forSegment(String recordTypeDeveloperName) {
        String segment = String.isBlank(recordTypeDeveloperName) ? 'Salaried' : recordTypeDeveloperName;
        Loan_Eligibility_Rule__mdt rule = rules.get(segment);
        if (rule == null) {
            throw new PolicyNotFoundException('No Loan Eligibility Rule is configured for segment "' + segment
                + '". Ask your admin to add one in Custom Metadata Types.');
        }
        switch on segment {
            when 'Self_Employed' {
                return new SelfEmployedEligibilityEvaluator(rule);
            }
            when else {
                return new SalariedEligibilityEvaluator(rule);
            }
        }
    }

    public static Loan_Eligibility_Rule__mdt policyFor(String recordTypeDeveloperName) {
        return rules.get(String.isBlank(recordTypeDeveloperName) ? 'Salaried' : recordTypeDeveloperName);
    }
}
