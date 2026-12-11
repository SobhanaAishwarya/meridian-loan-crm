/**
 * Nightly SLA escalation. Applications stuck in Documents Pending or Under Review for 7+ days are
 * flagged as Stale and a high-priority task goes to the owner, so no customer is silently forgotten.
 *
 * Batch Apex (not a scheduled flow) because the volume across all branches can exceed the
 * synchronous limits: each execute() gets fresh governor limits for up to 200 records.
 *
 * Schedule it with:  StaleApplicationBatch.scheduleNightly();
 */
public with sharing class StaleApplicationBatch implements Database.Batchable<SObject>, Database.Stateful, Schedulable {

    public static final Integer DEFAULT_STALE_DAYS = 7;
    public static final String JOB_NAME = 'Meridian - Stale Loan Escalation (1 AM daily)';

    private final Integer staleDays;
    @TestVisible private Integer flaggedCount = 0;
    @TestVisible private Integer failedCount = 0;
    @TestVisible private Map<String, Integer> staleByBranch = new Map<String, Integer>();

    public StaleApplicationBatch() {
        this(DEFAULT_STALE_DAYS);
    }

    public StaleApplicationBatch(Integer staleDays) {
        this.staleDays = staleDays;
    }

    public Database.QueryLocator start(Database.BatchableContext bc) {
        Date cutoff = Date.today().addDays(-staleDays);
        List<String> openStages = new List<String>{ 'Documents Pending', 'Under Review' };
        return Database.getQueryLocator([
            SELECT Id, Name, OwnerId, Stage__c, Branch__c, Last_Stage_Change__c
            FROM Loan_Application__c
            WHERE Stage__c IN :openStages
              AND Last_Stage_Change__c <= :cutoff
              AND Is_Stale__c = false
        ]);
    }

    public void execute(Database.BatchableContext bc, List<Loan_Application__c> scope) {
        List<Task> tasks = new List<Task>();
        for (Loan_Application__c app : scope) {
            app.Is_Stale__c = true;
            if (String.valueOf(app.OwnerId).startsWith('005')) {
                Integer days = app.Last_Stage_Change__c.daysBetween(Date.today());
                tasks.add(new Task(
                    WhatId = app.Id,
                    OwnerId = app.OwnerId,
                    Subject = ('ESCALATION: ' + app.Name + ' stuck in ' + app.Stage__c + ' for ' + days + ' days').left(255),
                    Priority = 'High',
                    Status = 'Not Started',
                    ActivityDate = Date.today()
                ));
            }
        }
        // Partial success: one bad record must not stop the whole branch's escalations.
        for (Database.SaveResult sr : Database.update(scope, false)) {
            if (sr.isSuccess()) {
                flaggedCount++;
            } else {
                failedCount++;
            }
        }
        if (!tasks.isEmpty()) {
            Database.insert(tasks, false);
        }
    }

    public void finish(Database.BatchableContext bc) {
        // Aggregate query: open escalations per branch, for the regional head's daily summary.
        for (AggregateResult ar : [
            SELECT Branch__c branch, COUNT(Id) total
            FROM Loan_Application__c
            WHERE Is_Stale__c = true
            GROUP BY Branch__c
        ]) {
            staleByBranch.put((String) ar.get('branch'), (Integer) ar.get('total'));
        }
        System.debug(LoggingLevel.INFO, 'Stale escalation finished. Flagged: ' + flaggedCount
            + ', failed: ' + failedCount + ', open escalations by branch: ' + staleByBranch);
    }

    // Schedulable entry point
    public void execute(SchedulableContext sc) {
        Database.executeBatch(new StaleApplicationBatch(), 200);
    }

    public static Id scheduleNightly() {
        return scheduleNightly(JOB_NAME);
    }

    // Job names are unique per org, so tests pass their own name to avoid clashing with the live nightly job.
    @TestVisible
    private static Id scheduleNightly(String jobName) {
        return System.schedule(jobName, '0 0 1 * * ?', new StaleApplicationBatch());
    }
}
