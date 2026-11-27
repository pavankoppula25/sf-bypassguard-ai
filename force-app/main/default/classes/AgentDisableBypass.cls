/**
 * Agentforce action: turn a user's automation bypass off now.
 * Example request: "Turn automation back on for the migration user."
 */
public with sharing class AgentDisableBypass {

    public class Request {
        @InvocableVariable(label='User' description='Username or email of the user whose bypass should end.' required=true)
        public String user;

        @InvocableVariable(label='Reason' description='Optional reason, for example "load finished".')
        public String reason;
    }

    public class Result {
        @InvocableVariable(label='Success' description='True when a bypass was found and turned off.')
        public Boolean success;

        @InvocableVariable(label='Message' description='What happened, to tell the user.')
        public String message;
    }

    @InvocableMethod(
        label='Disable Automation Bypass'
        description='Turns automation back on for one user by ending their bypass immediately. Recorded in the Bypass Log. Requires the Manage Automation Bypass permission.'
        category='Automation Bypass'
    )
    public static List<Result> disable(List<Request> requests) {
        List<Result> results = new List<Result>();
        for (Request request : requests) {
            Result result = new Result();
            try {
                AgentBypassSupport.requirePermission();
                User target = AgentBypassSupport.findUser(request.user);
                String reason = AgentBypassSupport.auditReason(String.isBlank(request.reason) ? 'Turned off through the agent' : request.reason);
                Boolean removed = AutomationBypassAdmin.disable(target.Id, reason);
                result.success = removed;
                result.message = removed
                    ? 'Automation is running again for ' + target.Name + ' (' + target.Username + ').'
                    : target.Name + ' (' + target.Username + ') had no bypass, so nothing changed.';
            } catch (Exception e) {
                result.success = false;
                result.message = 'Nothing was changed. ' + e.getMessage();
            }
            results.add(result);
        }
        return results;
    }
}
