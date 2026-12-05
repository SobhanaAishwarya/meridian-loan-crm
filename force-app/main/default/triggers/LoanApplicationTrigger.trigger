/** One trigger per object; all logic lives in the handler class. */
trigger LoanApplicationTrigger on Loan_Application__c (before insert, before update, after update) {
    if (TriggerControl.isBypassed()) {
        return;
    }
    if (Trigger.isBefore && Trigger.isInsert) {
        LoanApplicationTriggerHandler.beforeInsert(Trigger.new);
    } else if (Trigger.isBefore && Trigger.isUpdate) {
        LoanApplicationTriggerHandler.beforeUpdate(Trigger.new, Trigger.oldMap);
    } else if (Trigger.isAfter && Trigger.isUpdate) {
        LoanApplicationTriggerHandler.afterUpdate(Trigger.new, Trigger.oldMap);
    }
}
