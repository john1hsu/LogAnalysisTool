public with sharing class GitHubController {
    @AuraEnabled(cacheable=false)
    public static String dispatchFixWorkflow(String className, String errorFinding) {
        return GitHubService.dispatchFixWorkflow(className, errorFinding);
    }
}
