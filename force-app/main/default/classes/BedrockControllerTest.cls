@IsTest
private class BedrockControllerTest {
    private class MockSuccessCallout implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setBody('{"content":[{"type":"text","text":"Recent Log Retrieval"}]}');
            return res;
        }
    }

    private class MockErrorCallout implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(500);
            res.setBody('{"message":"Internal error"}');
            return res;
        }
    }

    @IsTest
    static void generate_success_returnsText() {
        Test.setMock(HttpCalloutMock.class, new MockSuccessCallout());
        Test.startTest();
        String result = BedrockController.generate('You are a titler.', 'Log facts', 64);
        Test.stopTest();
        Assert.areEqual('Recent Log Retrieval', result);
    }

    @IsTest
    static void generate_error_throwsAuraHandledException() {
        Test.setMock(HttpCalloutMock.class, new MockErrorCallout());
        Test.startTest();
        try {
            BedrockController.generate('system', 'prompt', 64);
            Assert.fail('Expected AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e.getMessage());
        }
        Test.stopTest();
    }
}
