# Agentforce Setup: Manage Bypasses by Chatting with an Agent

The framework includes four Apex actions that an Agentforce agent can call. Admins can then manage bypasses in plain language:

> *"Turn off validation rules and Flows for migration.user@acme.com for 4 hours. Reason: Wave 2 account load."*
> *"Which bypasses are active right now?"*
> *"What will fire if I load Loan__c records?"*
> *"Turn automation back on for the migration user."*

| Action (Apex class) | What it does | Changes data? |
|---|---|---|
| **Enable Automation Bypass** (`AgentEnableBypass`) | Turns on a time-boxed bypass for one named user | Yes |
| **Disable Automation Bypass** (`AgentDisableBypass`) | Ends a user's bypass now | Yes |
| **List Automation Bypasses** (`AgentListBypasses`) | Lists active bypasses, reasons and expiry times | No |
| **Check Automation Before a Data Load** (`AgentBypassAdvisor`) | Lists triggers and record-triggered Flows on an object and says which will still run | No |

## Safeguards

The agent can never do more than the console allows, and a few things it can do less:

- **Permission:** every action checks that the person talking to the agent has the **Manage Automation Bypass** custom permission (granted by the `Automation_Bypass_Admin` permission set).
- **One user only:** the agent can only target a single named, active user. Profile-wide and org-wide bypasses are only possible from the console, which asks for confirmation.
- **Expiry:** every bypass lasts 1–72 hours and turns itself off.
- **Audit:** every change is written to the Bypass Log, and the reason starts with `[Agentforce]` so agent-made changes are easy to report on.
- **Validated input:** the user, hours, reason and scope go through the same checks as the console. Bad input is rejected with a message the agent can relay.

## Set it up

Agentforce menus change between releases, so the steps below describe what to do rather than exact button names.

1. **Deploy the framework** (`force-app`) and assign the **Automation Bypass Admin** permission set to the admins who will use the agent.
2. **Open Agent Builder** for an employee-facing agent your admins use, or create a new one. Don't add these actions to a customer-facing agent.
3. **Create a topic** called *Automation Bypass*, with a description such as:
   > Helps Salesforce admins temporarily turn off triggers, Flows and validation rules for data migrations and deployments, check what automation will run on an object, and turn automation back on.
4. **Add the topic instructions**, for example:
   - Always confirm the user, what to bypass, how many hours and the reason before calling *Enable Automation Bypass*. Ask for any that are missing.
   - Prefer the narrowest bypass the user asks for. Use *Bypass All Automation* only when they say "everything".
   - Before a data load, offer to run *Check Automation Before a Data Load* on the object.
   - After any change, repeat the message the action returns.
5. **Add the four actions** to the topic, choosing the Apex actions in the *Automation Bypass* category. The labels and descriptions in the code tell the agent when to use each one and what to ask for.
6. **Test in the Agent Builder preview** with the example requests above, as a user who has the permission set and as one who doesn't. The second should be refused.
7. **Activate the agent**, then check the **Bypass Log** tab for `[Agentforce]` entries.

## Good practice

- Give agent access only to the admins who already manage migrations.
- Report on Bypass Log entries whose reason starts with `[Agentforce]`, for example weekly.
- Keep the expiry job scheduled (`scripts/apex/schedule-expiry-job.apex`), so forgotten bypasses still turn off.
