@IsTest
private class EmiCalculatorControllerTest {

    @TestSetup
    static void setup() {
        Loan_Product__c product = TestDataFactory.createProduct(true);
        Applicant__c applicant = TestDataFactory.createGoodApplicant();
        insert TestDataFactory.buildApplication(applicant.Id, product.Id, 500000, 36);
    }

    private static Id appId() {
        return [SELECT Id FROM Loan_Application__c LIMIT 1].Id;
    }

    private static User admin() {
        return TestDataFactory.createUserWithPermissionSet('Loan_CRM_Admin');
    }

    @IsTest
    static void snapshotReturnsTermsLimitsAndPolicy() {
        Id recordId = appId();
        System.runAs(admin()) {
            EmiCalculatorController.LoanSnapshot s = EmiCalculatorController.getLoanSnapshot(recordId);
            Assert.areEqual(500000, s.loanAmount);
            Assert.areEqual(11, s.interestRate);
            Assert.areEqual(2500000, s.maxAmount);
            Assert.areEqual(100000, s.monthlyIncome);
            Assert.areEqual(50, s.maxEmiRatio, 'Salaried policy caps EMI at 50% of income');
            Assert.areEqual(100, s.eligibilityScore);
            Assert.isTrue(s.editable, 'Draft applications are editable');
        }
    }

    @IsTest
    static void salesAgentDoesNotReceiveInternalScore() {
        Id productId = [SELECT Id FROM Loan_Product__c LIMIT 1].Id;
        User agent = TestDataFactory.createUserWithPermissionSet('Loan_Sales_Agent');
        System.runAs(agent) {
            Applicant__c a = TestDataFactory.buildApplicant('Salaried', 90000, 790, 32);
            insert a;
            Loan_Application__c app = TestDataFactory.buildApplication(a.Id, productId, 300000, 24);
            insert app;
            EmiCalculatorController.LoanSnapshot s = EmiCalculatorController.getLoanSnapshot(app.Id);
            Assert.areEqual('Eligible', s.eligibilityStatus, 'Agents can see the status');
            Assert.isNull(s.eligibilityScore, 'Field-level security hides the internal score from agents');
        }
    }

    @IsTest
    static void snapshotForUnknownIdIsNull() {
        Id fakeId = Loan_Application__c.SObjectType.getDescribe().getKeyPrefix() + '000000000001AAA';
        System.runAs(admin()) {
            Assert.isNull(EmiCalculatorController.getLoanSnapshot(fakeId));
        }
    }

    @IsTest
    static void updateLoanTermsSavesAndRescores() {
        Id recordId = appId();
        System.runAs(admin()) {
            Test.startTest();
            String status = EmiCalculatorController.updateLoanTerms(recordId, 800000, 48);
            Test.stopTest();
            Assert.areEqual('Eligible', status);
        }
        Loan_Application__c app = [SELECT Loan_Amount__c, Tenure_Months__c FROM Loan_Application__c WHERE Id = :recordId];
        Assert.areEqual(800000, app.Loan_Amount__c);
        Assert.areEqual(48, app.Tenure_Months__c);
    }

    @IsTest
    static void amountAboveProductLimitShowsValidationMessage() {
        Id recordId = appId();
        System.runAs(admin()) {
            try {
                EmiCalculatorController.updateLoanTerms(recordId, 9000000, 36);
                Assert.fail('Validation rule should block the amount');
            } catch (AuraHandledException e) {
                Assert.isTrue(e.getMessage().contains('within the limits'), e.getMessage());
            }
        }
    }

    @IsTest
    static void missingInputsAreRejected() {
        try {
            EmiCalculatorController.updateLoanTerms(appId(), null, 36);
            Assert.fail('Expected error');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('required'));
        }
    }

    @IsTest
    static void restrictedUserCannotUseCalculator() {
        Id recordId = appId();
        User restricted = TestDataFactory.createUserWithoutLoanAccess();
        System.runAs(restricted) {
            try {
                EmiCalculatorController.updateLoanTerms(recordId, 600000, 36);
                Assert.fail('A user without loan access must not change terms');
            } catch (AuraHandledException e) {
                Assert.isNotNull(e.getMessage());
            }
        }
    }
}
