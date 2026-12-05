/**
 * Central on/off switch and recursion guard for triggers.
 *  - Admins can pause all trigger logic for data migrations via the Automation Settings custom setting.
 *  - The recursion guard stops after-update side effects (e.g. creating tasks) from running twice when
 *    an approval-process field update re-fires the trigger in the same transaction.
 */
public with sharing class TriggerControl {

    private static Set<String> processedKeys = new Set<String>();

    public static Boolean isBypassed() {
        Automation_Settings__c settings = Automation_Settings__c.getInstance();
        return settings != null && settings.Bypass_Triggers__c == true;
    }

    /** True the first time a record is seen in a given context during this transaction. */
    public static Boolean firstRun(String context, Id recordId) {
        return processedKeys.add(context + ':' + recordId);
    }
}
