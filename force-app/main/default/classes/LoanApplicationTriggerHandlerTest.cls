@IsTest
private class LoanApplicationTriggerHandlerTest {

    @TestSetup
    static void setup() {
        Loan_Product__c product = TestDataFactory.createProduct(true);
        Applicant__c good = TestDataFactory.createGoodApplicant();
        insert TestDataFactory.buildApplication(good.Id, product.Id, 500000, 36);
    }

    private static Loan_Application__c reload(Id appId) {
        return [SELECT Id, Name, Stage__c, Interest_Rate__c, Eligibility_Status__c, Eligibility_Score__c, Eligibility_Notes__c,
                       Last_Stage_Change__c, Submitted_Date__c, Decision_Date__c, Is_Stale__c
                FROM Loan_Application__c WHERE Id = :appId];
    }

    private static Loan_Application__c existingApp() {
        return [SELECT Id, Applicant__c, Loan_Product__c FROM Loan_Application__c LIMIT 1];
    }

    @IsTest
    static void insertLocksRateAndScoresEligibility() {
        Loan_Application__c app = reload(existingApp().Id);
        Assert.areEqual(11, app.Interest_Rate__c, 'Rate should be copied from the product');
        Assert.areEqual('Eligible', app.Eligibility_Status__c, app.Eligibility_Notes__c);
        Assert.areEqual(100, app.Eligibility_Score__c);
        Assert.areEqual(Date.today(), app.Last_Stage_Change__c);
    }

    @IsTest
    static void cannotSendToReviewWithoutVerifiedDocuments() {
        Loan_Application__c app = existingApp();
        TestDataFactory.createDocuments(app.Id, 3, 'Received');
        app.Stage__c = 'Under Review';
        Test.startTest();
        Database.SaveResult sr = Database.update(app, false);
        Test.stopTest();
        Assert.isFalse(sr.isSuccess(), 'Update should be blocked');
        Assert.isTrue(sr.getErrors()[0].getMessage().contains('0 of 3 verified'), sr.getErrors()[0].getMessage());
    }

    @IsTest
    static void verifiedDocumentsAllowReviewAndStampDates() {
        Loan_Application__c app = existingApp();
        TestDataFactory.createDocuments(app.Id, 3, 'Verified');
        app.Stage__c = 'Under Review';
        Test.startTest();
        update app;
        Test.stopTest();
        Loan_Application__c after = reload(app.Id);
        Assert.areEqual('Under Review', after.Stage__c);
        Assert.areEqual(Date.today(), after.Submitted_Date__c);
    }

    @IsTest
    static void notEligibleApplicationCannotEnterReview() {
        Loan_Application__c app = existingApp();
        update new Applicant__c(Id = app.Applicant__c, Credit_Score__c = 550);
        TestDataFactory.createDocuments(app.Id, 2, 'Verified');
        app.Stage__c = 'Under Review';
        Database.SaveResult sr = Database.update(app, false);
        Assert.isFalse(sr.isSuccess());
        Assert.isTrue(sr.getErrors()[0].getMessage().contains('Not Eligible'), sr.getErrors()[0].getMessage());
    }

    @IsTest
    static void approvalCreatesExactlyOneDisbursementTask() {
        Loan_Application__c app = existingApp();
        TestDataFactory.createDocuments(app.Id, 2, 'Verified');
        app.Stage__c = 'Under Review';
        update app;

        Test.startTest();
        app.Stage__c = 'Approved';
        update app;
        update app; // a second save in the same transaction must not create a duplicate task
        Test.stopTest();

        Assert.areEqual(Date.today(), reload(app.Id).Decision_Date__c);
        Assert.areEqual(1, [SELECT COUNT() FROM Task WHERE WhatId = :app.Id AND Subject LIKE 'Disburse loan%']);
    }

    @IsTest
    static void rejectionCreatesLetterTask() {
        Loan_Application__c app = existingApp();
        app.Stage__c = 'Rejected';
        app.Rejection_Reason__c = 'Customer Withdrew';
        update app;
        Assert.areEqual(1, [SELECT COUNT() FROM Task WHERE WhatId = :app.Id AND Subject LIKE 'Send rejection letter%']);
    }

    @IsTest
    static void changingProductRelocksRate() {
        Loan_Application__c app = existingApp();
        Loan_Product__c premium = TestDataFactory.createProduct(false);
        premium.Interest_Rate__c = 9.5;
        insert premium;
        app.Loan_Product__c = premium.Id;
        update app;
        Assert.areEqual(9.5, reload(app.Id).Interest_Rate__c);
    }

    @IsTest
    static void highValueFlagFollowsLoanAmount() {
        Loan_Application__c app = existingApp();
        app.Loan_Amount__c = 1500000;
        update app;
        Assert.isTrue([SELECT High_Value_Loan__c FROM Loan_Application__c WHERE Id = :app.Id].High_Value_Loan__c,
            'Loans above 10 lakh must be flagged so the risk sharing rule applies');
        app.Loan_Amount__c = 900000;
        update app;
        Assert.isFalse([SELECT High_Value_Loan__c FROM Loan_Application__c WHERE Id = :app.Id].High_Value_Loan__c);
    }

    @IsTest
    static void bulkInsertAndUpdateOf200Records() {
        Loan_Application__c seed = existingApp();
        List<Loan_Application__c> apps = new List<Loan_Application__c>();
        for (Integer i = 0; i < 200; i++) {
            apps.add(TestDataFactory.buildApplication(seed.Applicant__c, seed.Loan_Product__c, 300000 + i * 1000, 48));
        }
        Test.startTest();
        insert apps;
        for (Loan_Application__c a : apps) {
            a.Loan_Amount__c = a.Loan_Amount__c + 5000;
        }
        update apps;
        Integer queriesUsed = Limits.getQueries();
        Test.stopTest();

        Assert.areEqual(200, [SELECT COUNT() FROM Loan_Application__c WHERE Id IN :apps AND Eligibility_Status__c = 'Eligible']);
        Assert.isTrue(queriesUsed < 20, 'Trigger must stay bulk-safe, used ' + queriesUsed + ' queries');
    }

    @IsTest
    static void bypassSwitchSkipsTriggerLogic() {
        insert new Automation_Settings__c(SetupOwnerId = UserInfo.getOrganizationId(), Bypass_Triggers__c = true);
        Loan_Application__c seed = existingApp();
        Loan_Application__c app = TestDataFactory.buildApplication(seed.Applicant__c, seed.Loan_Product__c, 200000, 24);
        insert app;
        Assert.isNull(reload(app.Id).Eligibility_Status__c, 'Bypassed trigger must not score the application');
    }

    @IsTest
    static void missingPolicyShowsErrorToUser() {
        EligibilityEvaluatorFactory.rules = new Map<String, Loan_Eligibility_Rule__mdt>();
        Loan_Application__c seed = existingApp();
        Database.SaveResult sr = Database.insert(
            TestDataFactory.buildApplication(seed.Applicant__c, seed.Loan_Product__c, 200000, 24), false);
        Assert.isFalse(sr.isSuccess());
        Assert.isTrue(sr.getErrors()[0].getMessage().contains('No Loan Eligibility Rule'));
    }

    @IsTest
    static void userWithoutAccessCannotCreateApplications() {
        Loan_Application__c seed = existingApp();
        User restricted = TestDataFactory.createUserWithoutLoanAccess();
        System.runAs(restricted) {
            Loan_Application__c app = TestDataFactory.buildApplication(seed.Applicant__c, seed.Loan_Product__c, 200000, 24);
            try {
                Database.insert(app, AccessLevel.USER_MODE);
                Assert.fail('A user without the Loan permission set must not create applications');
            } catch (Exception e) {
                Assert.isNotNull(e.getMessage());
            }
        }
    }
}
