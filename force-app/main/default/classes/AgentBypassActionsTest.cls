@IsTest
private class AgentBypassActionsTest {

    private static AgentEnableBypass.Request enableRequest(String user) {
        AgentEnableBypass.Request r = new AgentEnableBypass.Request();
        r.user = user;
        r.bypassValidationRules = true;
        r.bypassFlows = true;
        r.objects = 'Account';
        r.hours = 4;
        r.reason = 'Wave 2 account load';
        return r;
    }

    @IsTest
    static void enableListAndDisableThroughTheAgent() {
        BypassPermission.testOverride = true;
        String username = UserInfo.getUserName();

        AgentEnableBypass.Result enabled = AgentEnableBypass.enable(new List<AgentEnableBypass.Request>{ enableRequest(username) })[0];
        System.assertEquals(true, enabled.success, enabled.message);
        System.assert(enabled.message.contains('Flows; Validation Rules; Objects: Account'), enabled.message);

        Bypass_Log__c log = [SELECT Reason__c, Action__c FROM Bypass_Log__c WHERE Action__c = 'Enabled'];
        System.assertEquals('[Agentforce] Wave 2 account load', log.Reason__c, 'Agent changes are marked in the audit log');

        AgentListBypasses.Result listed = AgentListBypasses.listBypasses()[0];
        System.assertEquals(1, listed.activeCount);
        System.assert(listed.summary.contains('Wave 2 account load'), listed.summary);

        AgentDisableBypass.Request off = new AgentDisableBypass.Request();
        off.user = username;
        AgentDisableBypass.Result disabled = AgentDisableBypass.disable(new List<AgentDisableBypass.Request>{ off })[0];
        System.assertEquals(true, disabled.success, disabled.message);
        System.assertEquals(0, [SELECT COUNT() FROM Automation_Bypass__c]);
        System.assertEquals('[Agentforce] Turned off through the agent', [SELECT Reason__c FROM Bypass_Log__c WHERE Action__c = 'Disabled'].Reason__c);

        System.assertEquals(false, AgentDisableBypass.disable(new List<AgentDisableBypass.Request>{ off })[0].success, 'Nothing left to disable');
        System.assertEquals('No bypasses are active. All automation is running normally.', AgentListBypasses.listBypasses()[0].summary);
    }

    @IsTest
    static void refusesWithoutPermission() {
        BypassPermission.testOverride = false;
        AgentEnableBypass.Result result = AgentEnableBypass.enable(new List<AgentEnableBypass.Request>{ enableRequest(UserInfo.getUserName()) })[0];
        System.assertEquals(false, result.success);
        System.assert(result.message.contains('Manage Automation Bypass'), result.message);
        System.assertEquals(0, [SELECT COUNT() FROM Automation_Bypass__c]);

        System.assert(AgentListBypasses.listBypasses()[0].summary.contains('Manage Automation Bypass'));
        AgentBypassAdvisor.Request ask = new AgentBypassAdvisor.Request();
        ask.objectApiName = 'Account';
        System.assert(AgentBypassAdvisor.advise(new List<AgentBypassAdvisor.Request>{ ask })[0].summary.contains('Manage Automation Bypass'));
    }

    @IsTest
    static void keepsTheFrameworkSafeguards() {
        BypassPermission.testOverride = true;
        AgentEnableBypass.Request tooLong = enableRequest(UserInfo.getUserName());
        tooLong.hours = 500;
        AgentEnableBypass.Result result = AgentEnableBypass.enable(new List<AgentEnableBypass.Request>{ tooLong })[0];
        System.assertEquals(false, result.success);
        System.assert(result.message.contains('between 1 and 72'), result.message);

        AgentEnableBypass.Request nothing = enableRequest(UserInfo.getUserName());
        nothing.bypassFlows = false;
        nothing.bypassValidationRules = false;
        nothing.objects = null;
        System.assert(AgentEnableBypass.enable(new List<AgentEnableBypass.Request>{ nothing })[0].message.contains('at least one'));
    }

    @IsTest
    static void findsUsersByUsernameOrEmailOnly() {
        BypassPermission.testOverride = true;
        User me = [SELECT Username, Email FROM User WHERE Id = :UserInfo.getUserId()];
        System.assertEquals(UserInfo.getUserId(), AgentBypassSupport.findUser(me.Username).Id);

        AgentEnableBypass.Result unknown = AgentEnableBypass.enable(new List<AgentEnableBypass.Request>{ enableRequest('nobody@nowhere.invalid') })[0];
        System.assertEquals(false, unknown.success);
        System.assert(unknown.message.contains('could not find an active user'), unknown.message);

        AgentEnableBypass.Result blank = AgentEnableBypass.enable(new List<AgentEnableBypass.Request>{ enableRequest('  ') })[0];
        System.assert(blank.message.contains('which user'), blank.message);
        System.assertEquals(0, [SELECT COUNT() FROM Automation_Bypass__c], 'An org-wide or profile target is never possible through the agent');
    }

    @IsTest
    static void advisorActionReportsWhatStillRuns() {
        BypassPermission.testOverride = true;
        Map<String, Object> fields = new Map<String, Object>{
            'attributes' => new Map<String, Object>{ 'type' => 'ApexTrigger' },
            'Name' => 'AccountTrigger', 'Status' => 'Active',
            'Body' => 'trigger AccountTrigger on Account (before insert) { new LegacyAccountHandler().handle(); }',
            'UsageBeforeInsert' => true, 'UsageAfterInsert' => false, 'UsageBeforeUpdate' => false, 'UsageAfterUpdate' => false,
            'UsageBeforeDelete' => false, 'UsageAfterDelete' => false, 'UsageAfterUndelete' => false
        };
        BypassAdvisor.triggerOverride = new List<ApexTrigger>{ (ApexTrigger) JSON.deserialize(JSON.serialize(fields), ApexTrigger.class) };
        BypassAdvisor.classBodyOverride = new Map<String, String>{ 'LegacyAccountHandler' => 'public class LegacyAccountHandler { }' };
        BypassAdvisor.flowOverride = new List<Map<String, String>>();

        AgentBypassAdvisor.Request ask = new AgentBypassAdvisor.Request();
        ask.objectApiName = 'account';
        AgentBypassAdvisor.Result result = AgentBypassAdvisor.advise(new List<AgentBypassAdvisor.Request>{ ask })[0];
        System.assertEquals(1, result.stillRuns);
        System.assert(result.summary.contains('1 will still run: AccountTrigger'), result.summary);
        System.assert(result.details.contains('before insert'), result.details);
    }
}
