/**
 * Shared rules for the Agentforce bypass actions:
 * - the person talking to the agent must have the Manage Automation Bypass permission;
 * - a bypass can only target one named user, never a profile or the whole org;
 * - every change is audited with an "[Agentforce]" marker on the reason.
 */
public with sharing class AgentBypassSupport {

    public static final String AUDIT_PREFIX = '[Agentforce] ';

    public class AgentException extends Exception {}

    /** Finds one active user by exact username, or by email when exactly one active user has it. */
    public static User findUser(String identifier) {
        if (String.isBlank(identifier)) {
            throw new AgentException('Tell me which user the bypass is for, by username or email.');
        }
        String value = identifier.trim();
        List<User> byUsername = [SELECT Id, Name, Username FROM User WHERE Username = :value AND IsActive = true LIMIT 1];
        if (!byUsername.isEmpty()) {
            return byUsername[0];
        }
        List<User> byEmail = [SELECT Id, Name, Username FROM User WHERE Email = :value AND IsActive = true LIMIT 2];
        if (byEmail.size() == 1) {
            return byEmail[0];
        }
        if (byEmail.size() > 1) {
            throw new AgentException('More than one active user has the email ' + value + '. Give me the exact username instead.');
        }
        throw new AgentException('I could not find an active user with the username or email ' + value + '.');
    }

    public static void requirePermission() {
        if (!BypassPermission.has()) {
            throw new AgentException('You need the Manage Automation Bypass permission to change automation bypasses.');
        }
    }

    public static String auditReason(String reason) {
        return (AUDIT_PREFIX + (reason == null ? '' : reason.trim())).left(255);
    }
}
