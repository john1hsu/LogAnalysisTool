@IsTest
private class TraceFlagServiceTest {
    private class CreateNewMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            String endpoint = req.getEndpoint();
            String method = req.getMethod();

            if (method == 'GET' && endpoint.contains('DebugLevel')) {
                res.setStatusCode(200);
                res.setBody('{"records":[],"totalSize":0,"done":true}');
            } else if (method == 'POST' && endpoint.contains('DebugLevel')) {
                res.setStatusCode(201);
                res.setBody('{"id":"0bmTest000000001AAA","success":true}');
            } else if (method == 'GET' && endpoint.contains('TraceFlag')) {
                res.setStatusCode(200);
                res.setBody('{"records":[],"totalSize":0,"done":true}');
            } else if (method == 'POST' && endpoint.contains('TraceFlag')) {
                res.setStatusCode(201);
                res.setBody('{"id":"7tfTest000000001AAA","success":true}');
            }
            return res;
        }
    }

    private class UpdateExistingMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            String endpoint = req.getEndpoint();
            String method = req.getMethod();

            if (method == 'GET' && endpoint.contains('DebugLevel')) {
                res.setStatusCode(200);
                res.setBody('{"records":[{"Id":"0bmTest000000001AAA"}],"totalSize":1,"done":true}');
            } else if (method == 'GET' && endpoint.contains('TraceFlag')) {
                res.setStatusCode(200);
                res.setBody('{"records":[{"Id":"7tfTest000000001AAA"}],"totalSize":1,"done":true}');
            } else if (method == 'DELETE') {
                res.setStatusCode(204);
                res.setBody('');
            } else if (method == 'POST' && endpoint.contains('TraceFlag')) {
                res.setStatusCode(201);
                res.setBody('{"id":"7tfTest000000002AAA","success":true}');
            }
            return res;
        }
    }

    @IsTest
    static void enableTraceFlag_createsNewDebugLevelAndTraceFlag() {
        Test.setMock(HttpCalloutMock.class, new CreateNewMock());
        Test.startTest();
        TraceFlagService.enableTraceFlag();
        Test.stopTest();
    }

    @IsTest
    static void enableTraceFlag_updatesExistingTraceFlagAndReusesDebugLevel() {
        Test.setMock(HttpCalloutMock.class, new UpdateExistingMock());
        Test.startTest();
        TraceFlagService.enableTraceFlag();
        Test.stopTest();
    }
}
