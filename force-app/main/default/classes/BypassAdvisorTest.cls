@IsTest
private class BypassAdvisorTest {

    /** Built from JSON because NamespacePrefix cannot be set directly on an in-memory record. */
    private static ApexTrigger trig(String name, String body, String namespacePrefix) {
        Map<String, Object> fields = new Map<String, Object>{
            'attributes' => new Map<String, Object>{ 'type' => 'ApexTrigger' },
            'Name' => name, 'Body' => body, 'NamespacePrefix' => namespacePrefix, 'Status' => 'Active',
            'UsageBeforeInsert' => true, 'UsageAfterInsert' => true, 'UsageBeforeUpdate' => true, 'UsageAfterUpdate' => false,
            'UsageBeforeDelete' => false, 'UsageAfterDelete' => false, 'UsageAfterUndelete' => false
        };
        return (ApexTrigger) JSON.deserialize(JSON.serialize(fields), ApexTrigger.class);
    }

    @IsTest
    static void classifiesTriggersAndFlows() {
        BypassAdvisor.triggerOverride = new List<ApexTrigger>{
            trig('AccountTrigger', 'trigger AccountTrigger on Account (before insert) { new AccountTriggerHandler().run(); }', null),
            trig('AccountScoring', 'trigger AccountScoring on Account (after insert) { if (!AutomationBypass.isTriggerBypassed(\'AccountScoring\', Account.SObjectType)) { } }', null),
            trig('AccountLegacy', 'trigger AccountLegacy on Account (before update) { new LegacyHandler().go(); }', null),
            trig('CpqAccount', 'trigger CpqAccount on Account (after insert) { }', 'SBQQ')
        };
        BypassAdvisor.classBodyOverride = new Map<String, String>{
            'AccountTriggerHandler' => 'public with sharing class AccountTriggerHandler extends   TriggerHandler { }',
            'LegacyHandler' => 'public class LegacyHandler { public void go() {} }'
        };
        BypassAdvisor.flowOverride = new List<Map<String, String>>{
            new Map<String, String>{ 'apiName' => 'Account_Welcome_Email', 'label' => 'Account Welcome Email', 'triggerType' => 'RecordAfterSave' }
        };

        BypassAdvisor.Report report = BypassAdvisor.analyze('Account');
        System.assertEquals('Account', report.objectApiName);
        System.assertEquals(5, report.items.size());
        System.assertEquals(2, report.respects);
        System.assertEquals(2, report.willRun);
        System.assertEquals(1, report.checkManually);

        Map<String, BypassAdvisor.Item> byName = new Map<String, BypassAdvisor.Item>();
        for (BypassAdvisor.Item i : report.items) {
            byName.put(i.name, i);
        }
        System.assertEquals(BypassAdvisor.RESPECTS, byName.get('AccountTrigger').status);
        System.assert(byName.get('AccountTrigger').detail.contains('AccountTriggerHandler'));
        System.assertEquals(BypassAdvisor.RESPECTS, byName.get('AccountScoring').status);
        System.assertEquals(BypassAdvisor.WILL_RUN, byName.get('AccountLegacy').status);
        System.assertEquals(BypassAdvisor.WILL_RUN, byName.get('SBQQ__CpqAccount').status, 'Managed package triggers cannot be bypassed');
        System.assertEquals('before insert, after insert, before update', byName.get('AccountTrigger').runsOn);
        System.assertEquals('after save', byName.get('Account Welcome Email (Account_Welcome_Email)').runsOn);
        System.assert(report.summary.contains('2 will still run: AccountLegacy, SBQQ__CpqAccount.'), report.summary);
        System.assert(report.summary.contains('Validation rules cannot be read from Apex'), report.summary);
    }

    @IsTest
    static void reportsWhenNothingRuns() {
        BypassAdvisor.triggerOverride = new List<ApexTrigger>();
        BypassAdvisor.flowOverride = new List<Map<String, String>>();
        BypassAdvisor.Report report = BypassAdvisor.analyze('Contact');
        System.assert(report.summary.startsWith('No active Apex triggers or record-triggered Flows were found on Contact.'), report.summary);
    }

    @IsTest
    static void rejectsUnknownObjects() {
        for (String bad : new List<String>{ null, ' ', 'Not_A_Real_Object__c' }) {
            try {
                BypassAdvisor.analyze(bad);
                System.assert(false, 'Expected an error for ' + bad);
            } catch (BypassAdvisor.AdvisorException e) {
                System.assert(e.getMessage().contains('object'), e.getMessage());
            }
        }
    }

    @IsTest
    static void readsHandlerNamesAndBypassCalls() {
        System.assertEquals(new Set<String>{ 'AHandler', 'Other_Helper' }, BypassAdvisor.handlerNamesIn('new AHandler().run(); new  Other_Helper (x);'));
        System.assertEquals(0, BypassAdvisor.handlerNamesIn(null).size());
        System.assertEquals(true, BypassAdvisor.respectsBypass('class X extends\nTriggerHandler {}'));
        System.assertEquals(true, BypassAdvisor.respectsBypass('if (AutomationBypass.isFlowBypassed(null)) return;'));
        System.assertEquals(false, BypassAdvisor.respectsBypass('class X {}'));
        System.assertEquals(false, BypassAdvisor.respectsBypass(null));
    }

    @IsTest
    static void runsAgainstTheRealOrgMetadata() {
        // No assertions on counts: every org has different triggers and Flows. This covers the live queries.
        BypassAdvisor.Report report = BypassAdvisor.analyze('Account');
        System.assertNotEquals(null, report.summary);
    }

    @IsTest
    static void consoleControllerRunsTheAdvisor() {
        BypassController.permissionOverride = true;
        BypassAdvisor.triggerOverride = new List<ApexTrigger>();
        BypassAdvisor.flowOverride = new List<Map<String, String>>();
        System.assertEquals('Account', BypassController.analyzeObject('Account').objectApiName);
        try {
            BypassController.analyzeObject('Nope__c');
            System.assert(false, 'Expected an error');
        } catch (AuraHandledException e) {
            System.assert(e.getMessage().contains('no object'), e.getMessage());
        }
    }
}
