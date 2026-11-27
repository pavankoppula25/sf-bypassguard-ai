/**
 * Agentforce action: describe every current automation bypass.
 * Example request: "Which bypasses are active right now?"
 */
public with sharing class AgentListBypasses {

    public class Result {
        @InvocableVariable(label='Active Count' description='How many bypasses are active and not expired.')
        public Integer activeCount;

        @InvocableVariable(label='Summary' description='A plain-language list of the bypasses, to tell the user.')
        public String summary;
    }

    @InvocableMethod(
        label='List Automation Bypasses'
        description='Lists who currently has automation bypassed, what is bypassed, why, and when it expires. Requires the Manage Automation Bypass permission.'
        category='Automation Bypass'
    )
    public static List<Result> listBypasses() {
        Result result = new Result();
        try {
            AgentBypassSupport.requirePermission();
            List<String> lines = new List<String>();
            Integer active = 0;
            for (AutomationBypassAdmin.BypassInfo info : AutomationBypassAdmin.listAll()) {
                if (info.isExpired == true) {
                    continue;
                }
                active++;
                lines.add('- ' + info.targetName + ' (' + info.level + '): ' + info.scope +
                    (info.expiresAt == null ? '' : ', until ' + info.expiresAt.format()) +
                    (String.isBlank(info.reason) ? '' : '. Reason: ' + info.reason));
            }
            result.activeCount = active;
            result.summary = active == 0
                ? 'No bypasses are active. All automation is running normally.'
                : active + ' active bypass(es):\n' + String.join(lines, '\n');
        } catch (Exception e) {
            result.activeCount = 0;
            result.summary = e.getMessage();
        }
        return new List<Result>{ result };
    }
}
