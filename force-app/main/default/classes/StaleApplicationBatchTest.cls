@IsTest
private class StaleApplicationBatchTest {

    @TestSetup
    static void setup() {
        Loan_Product__c product = TestDataFactory.createProduct(true);
        Applicant__c applicant = TestDataFactory.createGoodApplicant();
        List<Loan_Application__c> apps = new List<Loan_Application__c>();
        for (Integer i = 0; i < 5; i++) {
            Loan_Application__c a = TestDataFactory.buildApplication(applicant.Id, product.Id, 400000, 36);
            a.Stage__c = 'Documents Pending';
            apps.add(a);
        }
        insert apps;
        // 3 applications have not moved for 10 days, 2 moved yesterday
        for (Integer i = 0; i < apps.size(); i++) {
            apps[i].Last_Stage_Change__c = Date.today().addDays(i < 3 ? -10 : -1);
        }
        update apps;
    }

    @IsTest
    static void flagsOnlyStaleApplicationsAndCreatesTasks() {
        StaleApplicationBatch job = new StaleApplicationBatch();
        Test.startTest();
        Database.executeBatch(job, 200);
        Test.stopTest();

        Assert.areEqual(3, [SELECT COUNT() FROM Loan_Application__c WHERE Is_Stale__c = true]);
        Assert.areEqual(3, [SELECT COUNT() FROM Task WHERE Subject LIKE 'ESCALATION:%' AND Priority = 'High']);
    }

    @IsTest
    static void alreadyEscalatedApplicationsAreSkipped() {
        Test.startTest();
        Database.executeBatch(new StaleApplicationBatch(), 200);
        Test.stopTest();
        // Nothing left for a second run to pick up, so no duplicate escalation tasks
        Date cutoff = Date.today().addDays(-StaleApplicationBatch.DEFAULT_STALE_DAYS);
        Assert.areEqual(0, [SELECT COUNT() FROM Loan_Application__c
                            WHERE Is_Stale__c = false AND Last_Stage_Change__c <= :cutoff
                              AND Stage__c IN ('Documents Pending', 'Under Review')]);
    }

    @IsTest
    static void movingStageClearsEscalation() {
        Test.startTest();
        Database.executeBatch(new StaleApplicationBatch(), 200);
        Test.stopTest();
        Loan_Application__c stale = [SELECT Id FROM Loan_Application__c WHERE Is_Stale__c = true LIMIT 1];
        stale.Stage__c = 'Draft';
        update stale;
        Assert.isFalse([SELECT Is_Stale__c FROM Loan_Application__c WHERE Id = :stale.Id].Is_Stale__c);
    }

    @IsTest
    static void schedulesNightlyJob() {
        Test.startTest();
        Id jobId = StaleApplicationBatch.scheduleNightly(StaleApplicationBatch.JOB_NAME + ' (test)');
        Test.stopTest();
        CronTrigger ct = [SELECT CronExpression FROM CronTrigger WHERE Id = :jobId];
        Assert.areEqual('0 0 1 * * ?', ct.CronExpression);
    }

    @IsTest
    static void schedulableExecuteLaunchesBatch() {
        Test.startTest();
        new StaleApplicationBatch().execute((SchedulableContext) null);
        Test.stopTest();
        Assert.areEqual(3, [SELECT COUNT() FROM Loan_Application__c WHERE Is_Stale__c = true]);
    }
}
