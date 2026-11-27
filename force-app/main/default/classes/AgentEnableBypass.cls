/**
 * Agentforce action: turn on a time-boxed automation bypass for one user.
 * Example request: "Turn off validation rules and Flows for migration.user@acme.com for 4 hours,
 * reason: Wave 2 account load."
 */
public with sharing class AgentEnableBypass {

    public class Request {
        @InvocableVariable(label='User' description='Username or email of the one user the bypass applies to, usually an integration or data migration user. Never a profile or the whole org.' required=true)
        public String user;

        @InvocableVariable(label='Bypass All Automation' description='True to skip triggers, Flows and validation rules together. Prefer the narrower options when the user names specific automation.')
        public Boolean bypassAll;

        @InvocableVariable(label='Bypass Triggers' description='True to skip Apex triggers that use the bypass framework.')
        public Boolean bypassTriggers;

        @InvocableVariable(label='Bypass Flows' description='True to skip record-triggered Flows that check the bypass.')
        public Boolean bypassFlows;

        @InvocableVariable(label='Bypass Validation Rules' description='True to skip validation rules that include the bypass condition.')
        public Boolean bypassValidationRules;

        @InvocableVariable(label='Objects' description='Optional comma-separated object API names to limit the bypass to, for example Account,Contact,Loan__c.')
        public String objects;

        @InvocableVariable(label='Trigger Handlers' description='Optional comma-separated trigger handler class names to skip, for example AccountTriggerHandler.')
        public String handlers;

        @InvocableVariable(label='Hours' description='How many hours until the bypass turns itself off, from 1 to 72. Ask the user if they did not say.' required=true)
        public Integer hours;

        @InvocableVariable(label='Reason' description='Why the bypass is needed, such as the migration, release or ticket number. Ask the user if they did not say.' required=true)
        public String reason;
    }

    public class Result {
        @InvocableVariable(label='Success' description='True when the bypass was turned on.')
        public Boolean success;

        @InvocableVariable(label='Message' description='What happened, to tell the user.')
        public String message;
    }

    @InvocableMethod(
        label='Enable Automation Bypass'
        description='Temporarily turns off triggers, Flows and/or validation rules for one named user, for example during a data load. The bypass expires automatically and is recorded in the Bypass Log. Requires the Manage Automation Bypass permission.'
        category='Automation Bypass'
    )
    public static List<Result> enable(List<Request> requests) {
        List<Result> results = new List<Result>();
        for (Request request : requests) {
            Result result = new Result();
            try {
                AgentBypassSupport.requirePermission();
                User target = AgentBypassSupport.findUser(request.user);

                AutomationBypassAdmin.Scope scope = new AutomationBypassAdmin.Scope();
                scope.all = request.bypassAll == true;
                scope.triggers = request.bypassTriggers == true;
                scope.flows = request.bypassFlows == true;
                scope.validationRules = request.bypassValidationRules == true;
                scope.objects = request.objects;
                scope.handlers = request.handlers;

                Automation_Bypass__c setting = AutomationBypassAdmin.enable(target.Id, scope, request.hours, AgentBypassSupport.auditReason(request.reason));
                result.success = true;
                result.message = 'Bypass on for ' + target.Name + ' (' + target.Username + '): ' + scope.describe() +
                    '. It turns off automatically at ' + setting.Expires_At__c.format() + ' and is recorded in the Bypass Log.';
            } catch (Exception e) {
                result.success = false;
                result.message = 'The bypass was not turned on. ' + e.getMessage();
            }
            results.add(result);
        }
        return results;
    }
}
