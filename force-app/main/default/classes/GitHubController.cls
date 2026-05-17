public with sharing class GitHubController {
    @AuraEnabled(cacheable=false)
    public static String dispatchFixWorkflow(String classNames, String errorFinding) {
        return GitHubService.dispatchFixWorkflow(classNames, errorFinding);
    }
}
