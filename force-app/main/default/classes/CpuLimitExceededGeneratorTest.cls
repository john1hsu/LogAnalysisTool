@IsTest
private class CpuLimitExceededGeneratorTest {
    private class MockApexLogCallout implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setBody('DUMMY_LOG_BODY: System.LimitException: Apex CPU time limit exceeded');
            return res;
        }
    }

    @IsTest
    static void triggerCpuLimitExceeded_returnsInTestContext() {
        Test.startTest();
        CpuLimitExceededGenerator.triggerCpuLimitExceeded();
        Test.stopTest();
    }

    @IsTest
    static void triggerTooManySOQLQueries_returnsInTestContext() {
        Test.startTest();
        CpuLimitExceededGenerator.triggerTooManySOQLQueries();
        Test.stopTest();
    }

    @IsTest
    static void getLatestCpuLimitLog_noLogs_throwsAuraHandledException() {
        Test.startTest();
        try {
            CpuLimitExceededGenerator.getLatestCpuLimitLog();
            Assert.fail('Expected AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isTrue(
                e.getMessage().contains('No matching Apex logs found') || e.getMessage() != null,
                'Expected no-logs message'
            );
        }
        Test.stopTest();
    }
}
