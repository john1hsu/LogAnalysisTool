@IsTest
private class GitHubServiceTest {
    private class MockSuccessCallout implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(204);
            res.setBody('');
            return res;
        }
    }

    private class MockErrorCallout implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(404);
            res.setBody('{"message":"Not Found"}');
            return res;
        }
    }

    @IsTest
    static void dispatchFixWorkflow_noSettings_throwsAuraHandledException() {
        // No GitHub_Settings__mdt record in test context by default
        Test.startTest();
        try {
            GitHubService.dispatchFixWorkflow('ExceptionGeneratorService', 'Too many SOQL queries');
            Assert.fail('Expected AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e.getMessage());
        }
        Test.stopTest();
    }

    @IsTest
    static void getSettings_noRecord_throwsAuraHandledException() {
        Test.startTest();
        try {
            GitHubService.getSettings();
            Assert.fail('Expected AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e.getMessage());
        }
        Test.stopTest();
    }
}
