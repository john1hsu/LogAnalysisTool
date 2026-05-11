public with sharing class TraceFlagService {
    private static final String BASE = 'callout:LogAnalysisToolAPI/services/data/v66.0/tooling';
    private static final String DEBUG_LEVEL_NAME = 'LogAnalysisToolLevel';

    public static void enableTraceFlag() {
        String debugLevelId = getOrCreateDebugLevel();
        upsertTraceFlag(debugLevelId);
    }

    private static String getOrCreateDebugLevel() {
        String soql = 'SELECT Id FROM DebugLevel WHERE DeveloperName = \'' + DEBUG_LEVEL_NAME + '\'';
        HttpResponse res = toolingRequest('GET', '/query?q=' + EncodingUtil.urlEncode(soql, 'UTF-8'), null, 'query DebugLevel');
        Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
        List<Object> records = (List<Object>) body.get('records');

        if (!records.isEmpty()) {
            return (String) ((Map<String, Object>) records[0]).get('Id');
        }

        Map<String, Object> payload = new Map<String, Object>{
            'DeveloperName' => DEBUG_LEVEL_NAME,
            'MasterLabel' => 'Log Analysis Tool Level',
            'ApexCode' => 'ERROR',
            'ApexProfiling' => 'NONE',
            'Callout' => 'INFO',
            'Database' => 'INFO',
            'System' => 'NONE',
            'Validation' => 'NONE',
            'Visualforce' => 'NONE',
            'Workflow' => 'NONE'
        };
        HttpResponse createRes = toolingRequest('POST', '/sobjects/DebugLevel/', JSON.serialize(payload), 'create DebugLevel');
        return (String) ((Map<String, Object>) JSON.deserializeUntyped(createRes.getBody())).get('id');
    }

    private static void upsertTraceFlag(String debugLevelId) {
        String userId = UserInfo.getUserId();
        String soql =
            'SELECT Id FROM TraceFlag WHERE TracedEntityId = \'' +
            userId +
            '\' AND LogType = \'USER_DEBUG\'';
        HttpResponse res = toolingRequest('GET', '/query?q=' + EncodingUtil.urlEncode(soql, 'UTF-8'), null, 'query TraceFlag');
        Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
        List<Object> records = (List<Object>) body.get('records');

        String expiryStr = Datetime.now().addMinutes(30).formatGMT('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\'');

        if (!records.isEmpty()) {
            String traceFlagId = (String) ((Map<String, Object>) records[0]).get('Id');
            toolingRequest('DELETE', '/sobjects/TraceFlag/' + traceFlagId, null, 'delete existing TraceFlag');
        }

        Map<String, Object> createPayload = new Map<String, Object>{
            'DebugLevelId' => debugLevelId,
            'ExpirationDate' => expiryStr,
            'LogType' => 'USER_DEBUG',
            'TracedEntityId' => userId
        };
        toolingRequest('POST', '/sobjects/TraceFlag/', JSON.serialize(createPayload), 'create TraceFlag');
    }

    private static HttpResponse toolingRequest(String method, String path, String bodyStr, String stepLabel) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint(BASE + path);
        req.setMethod(method);
        if (bodyStr != null) {
            req.setHeader('Content-Type', 'application/json');
            req.setBody(bodyStr);
        }
        HttpResponse res;
        try {
            res = new Http().send(req);
        } catch (CalloutException e) {
            throw new AuraHandledException('Callout failed at [' + stepLabel + ']: ' + e.getMessage());
        }
        Integer code = res.getStatusCode();
        if (code < 200 || code >= 300) {
            throw new AuraHandledException(
                'Tooling API error at [' + stepLabel + '] (HTTP ' + code + '): ' + res.getBody()
            );
        }
        return res;
    }
}
