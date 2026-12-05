/**
 * Contract for an eligibility policy. Each customer segment (Salaried, Self-Employed, and later
 * Pensioner, NRI...) gets its own implementation, so adding a segment never changes the trigger.
 */
public interface IEligibilityEvaluator {
    EligibilityResult evaluate(Loan_Application__c application, Applicant__c applicant, Decimal emi);
}
