/**
 * Agentforce action: explain which automation will run when records are loaded into an object.
 * Example request: "What will fire if I load Accounts?"
 */
public with sharing class AgentBypassAdvisor {

    public class Request {
        @InvocableVariable(label='Object' description='API name of the object being loaded or changed, for example Account or Loan__c.' required=true)
        public String objectApiName;
    }

    public class Result {
        @InvocableVariable(label='Summary' description='Plain-language summary of which triggers and Flows will be skipped, which will still run, and what to check manually.')
        public String summary;

        @InvocableVariable(label='Still Runs Count' description='How many automations will still run even with the bypass on.')
        public Integer stillRuns;

        @InvocableVariable(label='Details' description='One line per trigger or Flow, with its status and what to do.')
        public String details;
    }

    @InvocableMethod(
        label='Check Automation Before a Data Load'
        description='Lists the active Apex triggers and record-triggered Flows on an object and says which ones respect the automation bypass and which will still run. Read-only. Requires the Manage Automation Bypass permission.'
        category='Automation Bypass'
    )
    public static List<Result> advise(List<Request> requests) {
        List<Result> results = new List<Result>();
        for (Request request : requests) {
            Result result = new Result();
            try {
                AgentBypassSupport.requirePermission();
                BypassAdvisor.Report report = BypassAdvisor.analyze(request.objectApiName);
                List<String> lines = new List<String>();
                for (BypassAdvisor.Item item : report.items) {
                    lines.add('- ' + item.kind + ' ' + item.name + ' (' + item.runsOn + '): ' + item.status + '. ' + item.detail);
                }
                result.summary = report.summary;
                result.stillRuns = report.willRun;
                result.details = String.join(lines, '\n');
            } catch (Exception e) {
                result.summary = e.getMessage();
                result.stillRuns = 0;
                result.details = '';
            }
            results.add(result);
        }
        return results;
    }
}
