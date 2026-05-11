public with sharing class ApexLogService {
    public class ApexLogResult {
        @AuraEnabled public String logId;
        @AuraEnabled public String logUser;
        @AuraEnabled public Datetime logDate;
        @AuraEnabled public String logBody;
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

        ApexLog log = logs[0];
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
