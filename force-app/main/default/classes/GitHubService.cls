public with sharing class GitHubService {
    private static final String GITHUB_API = 'https://api.github.com';

    public class GitHubSettings {
        public String pat;
        public String repoOwner;
        public String repoName;
        public String workflowFile;
    }

    // Custom metadata is configuration deployed by admins and is not subject to CRUD checks.
    @SuppressWarnings('PMD.ApexCRUDViolation')
    public static GitHubSettings getSettings() {
        List<GitHub_Settings__mdt> records = [
            SELECT PAT__c, Repo_Owner__c, Repo_Name__c, Workflow_File__c
            FROM GitHub_Settings__mdt
            WHERE DeveloperName = 'Default'
            LIMIT 1
        ];
        if (records.isEmpty()) {
            throw new AuraHandledException(
                'GitHub_Settings__mdt record "Default" not found. Deploy and configure the custom metadata record.'
            );
        }
        GitHub_Settings__mdt rec = records[0];
        GitHubSettings s = new GitHubSettings();
        s.pat = rec.PAT__c;
        s.repoOwner = rec.Repo_Owner__c;
        s.repoName = rec.Repo_Name__c;
        s.workflowFile = rec.Workflow_File__c;
        return s;
    }

    // PAT is stored server-side in Custom Metadata. Named Credential cannot be used
    // because the token is configured dynamically per deployment.
    @SuppressWarnings('PMD.ApexSuggestUsingNamedCred,PMD.ApexCRUDViolation')
    public static String dispatchFixWorkflow(String classNames, String errorFinding) {
        GitHubSettings settings = getSettings();

        if (String.isBlank(settings.pat) || settings.pat == 'REPLACE_WITH_YOUR_GITHUB_PAT') {
            throw new AuraHandledException(
                'GitHub PAT not configured. Edit the GitHub_Settings.Default custom metadata record and set a valid Personal Access Token.'
            );
        }

        String endpoint =
            GITHUB_API +
            '/repos/' + settings.repoOwner +
            '/' + settings.repoName +
            '/actions/workflows/' + settings.workflowFile +
            '/dispatches';

        Map<String, Object> inputs = new Map<String, Object>{
            'class_names' => classNames,
            'error_finding' => errorFinding
        };
        Map<String, Object> body = new Map<String, Object>{
            'ref' => 'main',
            'inputs' => inputs
        };

        HttpRequest req = new HttpRequest();
        req.setEndpoint(endpoint);
        req.setMethod('POST');
        // The PAT is stored server-side in Custom Metadata (not in the browser).
        // A Named Credential cannot be used here because the token is configured dynamically.
        req.setHeader('Authorization', 'Bearer ' + settings.pat);
        req.setHeader('Accept', 'application/vnd.github+json');
        req.setHeader('X-GitHub-Api-Version', '2022-11-28');
        req.setHeader('Content-Type', 'application/json');
        req.setBody(JSON.serialize(body));

        HttpResponse res;
        try {
            res = new Http().send(req);
        } catch (CalloutException e) {
            throw new AuraHandledException('GitHub API callout failed: ' + e.getMessage());
        }

        // 204 No Content is the success response for workflow dispatch
        if (res.getStatusCode() != 204) {
            throw new AuraHandledException(
                'GitHub API returned HTTP ' + res.getStatusCode() + ': ' + res.getBody()
            );
        }

        return 'https://github.com/' + settings.repoOwner + '/' + settings.repoName + '/actions/workflows/' + settings.workflowFile;
    }
}
