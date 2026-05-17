public with sharing class ApexLogService {
    public class ApexLogSummary {
        @AuraEnabled public String logId;
        @AuraEnabled public String logUser;
        @AuraEnabled public Datetime logDate;
        @AuraEnabled public String operation;
        @AuraEnabled public Integer logLength;
    }

    public class ApexLogResult {
        @AuraEnabled public String logId;
        @AuraEnabled public String logUser;
        @AuraEnabled public Datetime logDate;
        @AuraEnabled public String logBody;
    }

    public static List<ApexLogSummary> getRecentLogs() {
        List<ApexLog> logs = [
            SELECT Id, LogUser.Name, LastModifiedDate, Operation, LogLength
            FROM ApexLog
            WHERE LogUser.Id = :UserInfo.getUserId()
            AND LogLength < 5000000
            ORDER BY LastModifiedDate DESC
            LIMIT 3
        ];
        if (logs.isEmpty()) {
            throw new AuraHandledException(
                'No matching Apex logs found. Logs may be too large (>5MB) or Debug Logs may not be enabled. Enable Debug Logs in Setup → Debug Logs, then trigger an error first.'
            );
        }
        List<ApexLogSummary> summaries = new List<ApexLogSummary>();
        for (ApexLog log : logs) {
            ApexLogSummary s = new ApexLogSummary();
            s.logId = log.Id;
            s.logUser = log.LogUser.Name;
            s.logDate = log.LastModifiedDate;
            s.operation = log.Operation;
            s.logLength = log.LogLength;
            summaries.add(s);
        }
        return summaries;
    }

    /**
     * Returns a page of the current user's Apex logs ordered by most recent.
     * Returns an empty list (not an exception) when no logs are found, so the
     * caller can distinguish "first page, nothing yet" from an error.
     */
    public static List<ApexLogSummary> getLogsPage(Integer pageSize, Integer offset) {
        List<ApexLog> logs = [
            SELECT Id, LogUser.Name, LastModifiedDate, Operation, LogLength
            FROM ApexLog
            WHERE LogUser.Id = :UserInfo.getUserId()
            AND LogLength < 5000000
            ORDER BY LastModifiedDate DESC
            LIMIT :pageSize
            OFFSET :offset
        ];
        List<ApexLogSummary> summaries = new List<ApexLogSummary>();
        for (ApexLog log : logs) {
            ApexLogSummary s = new ApexLogSummary();
            s.logId = log.Id;
            s.logUser = log.LogUser.Name;
            s.logDate = log.LastModifiedDate;
            s.operation = log.Operation;
            s.logLength = log.LogLength;
            summaries.add(s);
        }
        return summaries;
    }

    public static ApexLogResult getLogById(String logId) {
        List<ApexLog> logs = [
            SELECT Id, LogUser.Name, LastModifiedDate
            FROM ApexLog
            WHERE Id = :logId
            AND LogUser.Id = :UserInfo.getUserId()
            AND LogLength < 5000000
            LIMIT 1
        ];
        if (logs.isEmpty()) {
            throw new AuraHandledException('Log not found or access denied.');
        }
        return fetchLogBody(logs[0]);
    }

    public static ApexLogResult getLatestLog() {
        List<ApexLog> logs = [
            SELECT Id, LogUser.Name, LastModifiedDate, LogLength
            FROM ApexLog
            WHERE LogUser.Id = :UserInfo.getUserId()
            AND LogLength < 5000000
            ORDER BY LastModifiedDate DESC
            LIMIT 1
        ];
        if (logs.isEmpty()) {
            throw new AuraHandledException(
                'No matching Apex logs found. Logs may be too large (>5MB) or Debug Logs may not be enabled. Enable Debug Logs in Setup → Debug Logs, then trigger an error first.'
            );
        }
        return fetchLogBody(logs[0]);
    }

    public static String getLogSnippet(String logId) {
        List<ApexLog> logs = [
            SELECT Id
            FROM ApexLog
            WHERE Id = :logId
            AND LogUser.Id = :UserInfo.getUserId()
            LIMIT 1
        ];
        if (logs.isEmpty()) {
            throw new AuraHandledException('Log not found or access denied.');
        }
        String endpoint =
            'callout:LogAnalysisToolAPI/services/data/v66.0/tooling/sobjects/ApexLog/' +
            logId +
            '/Body/';
        HttpRequest req = new HttpRequest();
        req.setEndpoint(endpoint);
        req.setMethod('GET');
        req.setHeader('Range', 'bytes=0-999');
        HttpResponse res;
        try {
            res = new Http().send(req);
        } catch (CalloutException e) {
            throw new AuraHandledException('Callout failed: ' + e.getMessage());
        }
        if (res.getStatusCode() != 200 && res.getStatusCode() != 206) {
            throw new AuraHandledException(
                'Failed to retrieve log snippet (HTTP ' + res.getStatusCode() + ')'
            );
        }
        return res.getBody();
    }

    private static ApexLogResult fetchLogBody(ApexLog log) {
        String endpoint =
            'callout:LogAnalysisToolAPI/services/data/v66.0/tooling/sobjects/ApexLog/' +
            log.Id +
            '/Body/';

        HttpRequest req = new HttpRequest();
        req.setEndpoint(endpoint);
        req.setMethod('GET');
        req.setHeader('Range', 'bytes=0-49999');

        HttpResponse res;
        try {
            res = new Http().send(req);
        } catch (CalloutException e) {
            throw new AuraHandledException(
                'Callout failed: ' +
                e.getMessage() +
                '. Ensure the Named Credential "LogAnalysisToolAPI" is configured and authenticated in Setup → Named Credentials.'
            );
        }

        if (res.getStatusCode() != 200 && res.getStatusCode() != 206) {
            throw new AuraHandledException(
                'Failed to retrieve log body (HTTP ' + res.getStatusCode() + '): ' + res.getBody()
            );
        }

        ApexLogResult result = new ApexLogResult();
        result.logId = log.Id;
        result.logUser = log.LogUser.Name;
        result.logDate = log.LastModifiedDate;
        result.logBody = res.getBody().left(50000);
        return result;
    }
}
