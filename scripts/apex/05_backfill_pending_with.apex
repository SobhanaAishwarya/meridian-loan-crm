// One-off backfill: set Pending With for applications that were already in approval before the field existed.
Map<Id, String> queueTeam = new Map<Id, String>();
for (Group g : [SELECT Id, DeveloperName FROM Group WHERE Type = 'Queue' AND DeveloperName IN ('Credit_Officers', 'Branch_Managers')]) {
    queueTeam.put(g.Id, g.DeveloperName == 'Credit_Officers' ? 'Credit Officer' : 'Branch Manager');
}
List<Loan_Application__c> upd = new List<Loan_Application__c>();
for (ProcessInstanceWorkitem w : [SELECT ActorId, ProcessInstance.TargetObjectId FROM ProcessInstanceWorkitem
                                  WHERE ProcessInstance.TargetObject.Type = 'Loan_Application__c']) {
    if (queueTeam.containsKey(w.ActorId)) {
        upd.add(new Loan_Application__c(Id = w.ProcessInstance.TargetObjectId, Pending_With__c = queueTeam.get(w.ActorId)));
    }
}
update upd;
System.debug('BACKFILLED ' + upd.size() + ': ' + JSON.serialize([SELECT Pending_With__c p, COUNT(Id) c FROM Loan_Application__c WHERE Pending_With__c != null GROUP BY Pending_With__c]));
