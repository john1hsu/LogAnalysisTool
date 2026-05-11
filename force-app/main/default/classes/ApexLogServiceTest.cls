@IsTest
private class ApexLogServiceTest {
    private class MockApexLogCallout implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setBody('DUMMY_LOG_BODY: System.LimitException: Apex CPU time limit exceeded');
            return res;
        }
    }

    @IsTest
    static void getLatestLog_noLogs_throwsAuraHandledException() {
        Test.startTest();
        try {
            ApexLogService.getLatestLog();
            Assert.fail('Expected AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e.getMessage(), 'Expected exception message');
        }
        Test.stopTest();
    }
}
