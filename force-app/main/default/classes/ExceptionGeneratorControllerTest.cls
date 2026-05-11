@IsTest
private class ExceptionGeneratorControllerTest {
    private class MockApexLogCallout implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setBody('DUMMY_LOG_BODY: System.LimitException: Apex CPU time limit exceeded');
            return res;
        }
    }

    private class MockTraceFlagCallout implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            String endpoint = req.getEndpoint();
            String method = req.getMethod();
            if (method == 'GET' && endpoint.contains('DebugLevel')) {
                res.setStatusCode(200);
                res.setBody('{"records":[{"Id":"0bmTest000000001AAA"}],"totalSize":1,"done":true}');
            } else if (method == 'GET' && endpoint.contains('TraceFlag')) {
                res.setStatusCode(200);
                res.setBody('{"records":[],"totalSize":0,"done":true}');
            } else if (method == 'POST') {
                res.setStatusCode(201);
                res.setBody('{"id":"7tfTest000000001AAA","success":true}');
            }
            return res;
        }
    }

    @IsTest
    static void triggerTooManySOQLQueries_returnsInTestContext() {
        Test.startTest();
        ExceptionGeneratorController.triggerTooManySOQLQueries();
        Test.stopTest();
    }

    @IsTest
    static void triggerCalloutAfterDml_returnsInTestContext() {
        Test.startTest();
        ExceptionGeneratorController.triggerCalloutAfterDml();
        Test.stopTest();
    }

    @IsTest
    static void triggerStackOverflow_returnsInTestContext() {
        Test.startTest();
        ExceptionGeneratorController.triggerStackOverflow();
        Test.stopTest();
    }

    @IsTest
    static void enableTraceFlag_delegatesToService() {
        Test.setMock(HttpCalloutMock.class, new MockTraceFlagCallout());
        Test.startTest();
        ExceptionGeneratorController.enableTraceFlag();
        Test.stopTest();
    }

    @IsTest
    static void getLatestLog_noLogs_throwsAuraHandledException() {
        Test.startTest();
        try {
            ExceptionGeneratorController.getLatestLog();
            Assert.fail('Expected AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e.getMessage(), 'Expected exception message');
        }
        Test.stopTest();
    }

    @IsTest
    static void getRecentLogs_noLogs_throwsAuraHandledException() {
        Test.startTest();
        try {
            ExceptionGeneratorController.getRecentLogs();
            Assert.fail('Expected AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e.getMessage(), 'Expected exception message');
        }
        Test.stopTest();
    }

    @IsTest
    static void getLogById_notFound_throwsAuraHandledException() {
        Test.startTest();
        try {
            ExceptionGeneratorController.getLogById('000000000000000AAA');
            Assert.fail('Expected AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e.getMessage(), 'Expected exception message');
        }
        Test.stopTest();
    }
}
