public with sharing class TraceFlagService {
    private static final String BASE = 'callout:LogAnalysisToolAPI/services/data/v66.0/tooling';
    private static final String DEBUG_LEVEL_NAME = 'LogAnalysisToolLevel';

    public static void enableTraceFlag() {
        String debugLevelId = getOrCreateDebugLevel();
        upsertTraceFlag(debugLevelId);
    }

    private static String getOrCreateDebugLevel() {
        String soql = 'SELECT Id FROM DebugLevel WHERE DeveloperName = \'' + DEBUG_LEVEL_NAME + '\'';
        HttpResponse res = toolingRequest('GET', '/query?q=' + EncodingUtil.urlEncode(soql, 'UTF-8'), null);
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
            'Wave' => 'NONE',
            'Workflow' => 'NONE'
        };
        HttpResponse createRes = toolingRequest('POST', '/sobjects/DebugLevel/', JSON.serialize(payload));
        return (String) ((Map<String, Object>) JSON.deserializeUntyped(createRes.getBody())).get('id');
    }

    private static void upsertTraceFlag(String debugLevelId) {
        String userId = UserInfo.getUserId();
        String soql =
            'SELECT Id FROM TraceFlag WHERE TracedEntityId = \'' +
            userId +
            '\' AND LogType = \'USER_DEBUG\'';
        HttpResponse res = toolingRequest('GET', '/query?q=' + EncodingUtil.urlEncode(soql, 'UTF-8'), null);
        Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
        List<Object> records = (List<Object>) body.get('records');

        String expiryStr = Datetime.now().addMinutes(30).formatGMT('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\'');
        Map<String, Object> payload = new Map<String, Object>{
            'DebugLevelId' => debugLevelId,
            'ExpirationDate' => expiryStr
        };

        if (!records.isEmpty()) {
            String traceFlagId = (String) ((Map<String, Object>) records[0]).get('Id');
            toolingRequest('PATCH', '/sobjects/TraceFlag/' + traceFlagId, JSON.serialize(payload));
        } else {
            payload.put('LogType', 'USER_DEBUG');
            payload.put('TracedEntityId', userId);
            toolingRequest('POST', '/sobjects/TraceFlag/', JSON.serialize(payload));
        }
    }

    private static HttpResponse toolingRequest(String method, String path, String bodyStr) {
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
            throw new AuraHandledException('Callout failed: ' + e.getMessage());
        }
        Integer code = res.getStatusCode();
        if (code < 200 || code >= 300) {
            throw new AuraHandledException('Tooling API error (HTTP ' + code + '): ' + res.getBody());
        }
        return res;
    }
}
