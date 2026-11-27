/**
 * One place to check whether the running user may change automation bypasses.
 * Used by the Agentforce actions; the console controller performs the same check.
 */
public with sharing class BypassPermission {

    public static final String NAME = 'Manage_Automation_Bypass';

    @TestVisible
    private static Boolean testOverride;

    public static Boolean has() {
        return testOverride != null ? testOverride : FeatureManagement.checkPermission(NAME);
    }
}
