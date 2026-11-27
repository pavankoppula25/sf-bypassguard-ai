/**
 * Answers "what automation will run if I load records into this object?"
 *
 * - Apex triggers: read from ApexTrigger. A trigger respects the bypass when it, or the handler
 *   class it creates, extends TriggerHandler or calls AutomationBypass.
 * - Record-triggered Flows: read from FlowDefinitionView. Apex cannot read a Flow's elements,
 *   so each one is listed for a manual check.
 * - Validation rules: not readable from Apex, so the summary reminds the user to check them.
 */
public with sharing class BypassAdvisor {

    public static final String RESPECTS = 'Respects bypass';
    public static final String WILL_RUN = 'Will still run';
    public static final String CHECK = 'Check manually';

    public class AdvisorException extends Exception {}

    public class Item {
        @AuraEnabled public String kind;
        @AuraEnabled public String name;
        @AuraEnabled public String runsOn;
        @AuraEnabled public String status;
        @AuraEnabled public String detail;
    }

    public class Report {
        @AuraEnabled public String objectApiName;
        @AuraEnabled public List<Item> items = new List<Item>();
        @AuraEnabled public Integer respects = 0;
        @AuraEnabled public Integer willRun = 0;
        @AuraEnabled public Integer checkManually = 0;
        @AuraEnabled public String summary;
    }

    /** Test seams: setup metadata differs per org, so tests supply their own. */
    @TestVisible private static List<ApexTrigger> triggerOverride;
    @TestVisible private static Map<String, String> classBodyOverride;
    @TestVisible private static List<Map<String, String>> flowOverride;

    private static final List<String> RECORD_TRIGGERS = new List<String>{ 'RecordBeforeSave', 'RecordAfterSave', 'RecordBeforeDelete' };

    public static Report analyze(String objectApiName) {
        String apiName = resolveObject(objectApiName);
        Report report = new Report();
        report.objectApiName = apiName;

        for (Item item : analyzeTriggers(apiName)) {
            add(report, item);
        }
        Boolean flowsMatchedByObject = true;
        List<Item> flows;
        try {
            flows = analyzeFlows(apiName, true);
        } catch (Exception e) {
            // Older API versions cannot filter Flows by object; list every record-triggered Flow instead.
            flowsMatchedByObject = false;
            flows = analyzeFlows(apiName, false);
        }
        for (Item item : flows) {
            add(report, item);
        }
        report.summary = summarize(report, flowsMatchedByObject);
        return report;
    }

    // ------------------------------------------------------------------
    // Triggers
    // ------------------------------------------------------------------

    private static List<Item> analyzeTriggers(String apiName) {
        List<ApexTrigger> triggers = triggerOverride != null ? triggerOverride : [
            SELECT Name, NamespacePrefix, Body, Status, UsageBeforeInsert, UsageAfterInsert, UsageBeforeUpdate,
                   UsageAfterUpdate, UsageBeforeDelete, UsageAfterDelete, UsageAfterUndelete
            FROM ApexTrigger
            WHERE TableEnumOrId = :apiName AND Status = 'Active'
            ORDER BY Name
        ];

        Set<String> handlerNames = new Set<String>();
        Map<String, Set<String>> handlersByTrigger = new Map<String, Set<String>>();
        for (ApexTrigger t : triggers) {
            Set<String> names = handlerNamesIn(t.Body);
            handlersByTrigger.put(t.Name, names);
            handlerNames.addAll(names);
        }
        Map<String, String> classBodies = classBodies(handlerNames);

        List<Item> items = new List<Item>();
        for (ApexTrigger t : triggers) {
            Item item = new Item();
            item.kind = 'Apex trigger';
            item.name = String.isBlank(t.NamespacePrefix) ? t.Name : t.NamespacePrefix + '__' + t.Name;
            item.runsOn = triggerEvents(t);
            if (String.isNotBlank(t.NamespacePrefix)) {
                item.status = WILL_RUN;
                item.detail = 'Belongs to the ' + t.NamespacePrefix + ' managed package, which this framework cannot switch off. Check the package for its own bypass setting.';
            } else if (respectsBypass(t.Body)) {
                item.status = RESPECTS;
                item.detail = 'Calls AutomationBypass directly.';
            } else {
                String awareHandler = null;
                for (String handler : handlersByTrigger.get(t.Name)) {
                    if (respectsBypass(classBodies.get(handler.toLowerCase()))) {
                        awareHandler = handler;
                    }
                }
                if (awareHandler != null) {
                    item.status = RESPECTS;
                    item.detail = 'Runs ' + awareHandler + ', which extends TriggerHandler.';
                } else {
                    item.status = WILL_RUN;
                    item.detail = 'Neither the trigger nor its handler checks the bypass. Extend TriggerHandler or add an AutomationBypass.isTriggerBypassed check.';
                }
            }
            items.add(item);
        }
        return items;
    }

    @TestVisible
    private static Set<String> handlerNamesIn(String body) {
        Set<String> names = new Set<String>();
        if (String.isBlank(body)) {
            return names;
        }
        Matcher m = Pattern.compile('new\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*\\(').matcher(body);
        while (m.find()) {
            names.add(m.group(1));
        }
        return names;
    }

    @TestVisible
    private static Boolean respectsBypass(String body) {
        if (String.isBlank(body)) {
            return false;
        }
        String compact = body.replaceAll('\\s+', ' ').toLowerCase();
        return compact.contains('extends triggerhandler') || compact.contains('automationbypass.');
    }

    private static Map<String, String> classBodies(Set<String> names) {
        Map<String, String> bodies = new Map<String, String>();
        if (classBodyOverride != null) {
            for (String key : classBodyOverride.keySet()) {
                bodies.put(key.toLowerCase(), classBodyOverride.get(key));
            }
            return bodies;
        }
        if (names.isEmpty()) {
            return bodies;
        }
        for (ApexClass c : [SELECT Name, Body FROM ApexClass WHERE Name IN :names AND NamespacePrefix = null]) {
            bodies.put(c.Name.toLowerCase(), c.Body);
        }
        return bodies;
    }

    private static String triggerEvents(ApexTrigger t) {
        List<String> events = new List<String>();
        if (t.UsageBeforeInsert) { events.add('before insert'); }
        if (t.UsageAfterInsert) { events.add('after insert'); }
        if (t.UsageBeforeUpdate) { events.add('before update'); }
        if (t.UsageAfterUpdate) { events.add('after update'); }
        if (t.UsageBeforeDelete) { events.add('before delete'); }
        if (t.UsageAfterDelete) { events.add('after delete'); }
        if (t.UsageAfterUndelete) { events.add('after undelete'); }
        return String.join(events, ', ');
    }

    // ------------------------------------------------------------------
    // Flows
    // ------------------------------------------------------------------

    private static List<Item> analyzeFlows(String apiName, Boolean filterByObject) {
        List<Map<String, String>> flows = flowOverride != null ? flowOverride : queryFlows(apiName, filterByObject);
        List<Item> items = new List<Item>();
        for (Map<String, String> f : flows) {
            Item item = new Item();
            item.kind = 'Record-triggered Flow';
            item.name = f.get('label') + ' (' + f.get('apiName') + ')';
            item.runsOn = flowTiming(f.get('triggerType'));
            item.status = CHECK;
            item.detail = (filterByObject ? '' : 'Could not confirm which object this Flow runs on. ') +
                'Make sure it starts with the Check Automation Bypass action or a Decision on $Setup.Automation_Bypass__c.';
            items.add(item);
        }
        return items;
    }

    private static List<Map<String, String>> queryFlows(String apiName, Boolean filterByObject) {
        // Dynamic SOQL binds local variables, so copy the list into one.
        List<String> recordTriggers = RECORD_TRIGGERS;
        String soql = 'SELECT ApiName, Label, TriggerType' + (filterByObject ? ', TriggerObjectOrEventId' : '') +
            ' FROM FlowDefinitionView WHERE IsActive = true AND TriggerType IN :recordTriggers ORDER BY Label';
        Set<String> matchIds = new Set<String>{ apiName.toLowerCase() };
        if (filterByObject) {
            for (EntityDefinition e : [SELECT DurableId FROM EntityDefinition WHERE QualifiedApiName = :apiName]) {
                matchIds.add(String.valueOf(e.DurableId).toLowerCase());
            }
        }
        List<Map<String, String>> result = new List<Map<String, String>>();
        for (SObject row : Database.query(soql)) {
            if (filterByObject) {
                Object target = row.get('TriggerObjectOrEventId');
                if (target == null || !matchIds.contains(String.valueOf(target).toLowerCase())) {
                    continue;
                }
            }
            result.add(new Map<String, String>{
                'apiName' => String.valueOf(row.get('ApiName')),
                'label' => String.valueOf(row.get('Label')),
                'triggerType' => String.valueOf(row.get('TriggerType'))
            });
        }
        return result;
    }

    private static String flowTiming(String triggerType) {
        if (triggerType == 'RecordBeforeSave') { return 'before save'; }
        if (triggerType == 'RecordAfterSave') { return 'after save'; }
        if (triggerType == 'RecordBeforeDelete') { return 'before delete'; }
        return triggerType;
    }

    // ------------------------------------------------------------------
    // Helpers
    // ------------------------------------------------------------------

    private static String resolveObject(String objectApiName) {
        if (String.isBlank(objectApiName)) {
            throw new AdvisorException('Name the object to check, for example Account or Loan__c.');
        }
        Schema.SObjectType t = Schema.getGlobalDescribe().get(objectApiName.trim().toLowerCase());
        if (t == null) {
            throw new AdvisorException('There is no object called "' + objectApiName.trim() + '" in this org.');
        }
        return t.getDescribe().getName();
    }

    private static void add(Report report, Item item) {
        report.items.add(item);
        if (item.status == RESPECTS) { report.respects++; }
        else if (item.status == WILL_RUN) { report.willRun++; }
        else { report.checkManually++; }
    }

    private static String summarize(Report report, Boolean flowsMatchedByObject) {
        List<String> parts = new List<String>();
        Integer triggers = 0;
        for (Item i : report.items) {
            if (i.kind == 'Apex trigger') { triggers++; }
        }
        if (report.items.isEmpty()) {
            parts.add('No active Apex triggers or record-triggered Flows were found on ' + report.objectApiName + '.');
        } else {
            parts.add('On ' + report.objectApiName + ': ' + triggers + ' active trigger(s) and ' + (report.items.size() - triggers) + ' record-triggered Flow(s).');
            if (report.respects > 0) {
                parts.add(report.respects + ' will be skipped when the bypass is on.');
            }
            if (report.willRun > 0) {
                List<String> names = new List<String>();
                for (Item i : report.items) {
                    if (i.status == WILL_RUN) { names.add(i.name); }
                }
                parts.add(report.willRun + ' will still run: ' + String.join(names, ', ') + '.');
            }
            if (report.checkManually > 0) {
                parts.add(report.checkManually + ' Flow(s) need a manual check that they test the bypass' +
                    (flowsMatchedByObject ? '.' : ' (this org could not filter Flows by object, so all record-triggered Flows are listed).'));
            }
        }
        parts.add('Validation rules cannot be read from Apex: confirm each one includes the bypass condition.');
        return String.join(parts, ' ');
    }
}
