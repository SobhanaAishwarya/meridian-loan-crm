/**
 * Controller for the emiCalculator LWC on the Loan Application record page.
 * Runs in user mode so sharing, object and field-level security are enforced.
 */
public with sharing class EmiCalculatorController {

    private static final Set<String> EDITABLE_STAGES = new Set<String>{ 'Draft', 'Documents Pending' };

    public class LoanSnapshot {
        @AuraEnabled public String applicationNumber;
        @AuraEnabled public String productName;
        @AuraEnabled public String stage;
        @AuraEnabled public Boolean editable;
        @AuraEnabled public Decimal loanAmount;
        @AuraEnabled public Decimal tenureMonths;
        @AuraEnabled public Decimal interestRate;
        @AuraEnabled public Decimal minAmount;
        @AuraEnabled public Decimal maxAmount;
        @AuraEnabled public Decimal maxTenure;
        @AuraEnabled public Decimal monthlyIncome;
        @AuraEnabled public Decimal maxEmiRatio;
        @AuraEnabled public String eligibilityStatus;
        @AuraEnabled public Decimal eligibilityScore;
    }

    @AuraEnabled(cacheable=true)
    public static LoanSnapshot getLoanSnapshot(Id recordId) {
        List<Loan_Application__c> apps = [
            SELECT Id, Name, Stage__c, Loan_Amount__c, Tenure_Months__c, Interest_Rate__c,
                   Eligibility_Status__c, Eligibility_Score__c,
                   Loan_Product__r.Name, Loan_Product__r.Min_Amount__c, Loan_Product__r.Max_Amount__c,
                   Loan_Product__r.Max_Tenure_Months__c, Loan_Product__r.Interest_Rate__c,
                   Applicant__r.Monthly_Income__c, Applicant__r.RecordType.DeveloperName
            FROM Loan_Application__c
            WHERE Id = :recordId
            LIMIT 1
        ];
        if (apps.isEmpty()) {
            return null;
        }
        // Sharing is enforced by "with sharing"; stripInaccessible removes fields this user may not see
        // (e.g. a Sales Agent never receives the internal eligibility score) and throws if the
        // user has no access to the object at all.
        Loan_Application__c app = (Loan_Application__c) Security.stripInaccessible(AccessType.READABLE, apps).getRecords()[0];
        LoanSnapshot s = new LoanSnapshot();
        s.applicationNumber = app.Name;
        s.stage = app.Stage__c;
        s.editable = EDITABLE_STAGES.contains(app.Stage__c);
        s.loanAmount = app.Loan_Amount__c;
        s.tenureMonths = app.Tenure_Months__c;
        s.interestRate = app.Interest_Rate__c != null ? app.Interest_Rate__c : app.Loan_Product__r?.Interest_Rate__c;
        s.productName = app.Loan_Product__r?.Name;
        s.minAmount = app.Loan_Product__r?.Min_Amount__c;
        s.maxAmount = app.Loan_Product__r?.Max_Amount__c;
        s.maxTenure = app.Loan_Product__r?.Max_Tenure_Months__c;
        s.monthlyIncome = app.Applicant__r?.Monthly_Income__c;
        Loan_Eligibility_Rule__mdt policy = EligibilityEvaluatorFactory.policyFor(app.Applicant__r?.RecordType?.DeveloperName);
        s.maxEmiRatio = policy?.Max_EMI_Ratio__c;
        s.eligibilityStatus = app.Eligibility_Status__c;
        // isSet: the field is absent (not just blank) when stripInaccessible removed it for this user
        s.eligibilityScore = app.isSet('Eligibility_Score__c') ? app.Eligibility_Score__c : null;
        return s;
    }

    /** Saves the terms the customer chose in the calculator. The trigger re-runs the eligibility check. */
    @AuraEnabled
    public static String updateLoanTerms(Id recordId, Decimal loanAmount, Integer tenureMonths) {
        if (recordId == null || loanAmount == null || tenureMonths == null) {
            throw newAuraError('Loan amount and tenure are required.');
        }
        Loan_Application__c app = new Loan_Application__c(
            Id = recordId, Loan_Amount__c = loanAmount, Tenure_Months__c = tenureMonths);
        try {
            Database.update(app, AccessLevel.USER_MODE);
        } catch (DmlException e) {
            throw newAuraError(e.getDmlMessage(0));
        } catch (Exception e) {
            throw newAuraError(e.getMessage());
        }
        return [SELECT Eligibility_Status__c FROM Loan_Application__c WHERE Id = :recordId WITH USER_MODE].Eligibility_Status__c;
    }

    private static AuraHandledException newAuraError(String message) {
        AuraHandledException ex = new AuraHandledException(message);
        ex.setMessage(message); // so tests and logs see the real text
        return ex;
    }
}
