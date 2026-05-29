@IsTest
private class BedrockServiceTest {
    private class MockSuccessCallout implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setBody('{"content":[{"type":"text","text":"Too Many SOQL Queries"}],"stop_reason":"end_turn"}');
            return res;
        }
    }

    private class MockMultiBlockCallout implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setBody('{"content":[{"type":"text","text":"Hello "},{"type":"text","text":"World"}]}');
            return res;
        }
    }

    private class MockErrorCallout implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(403);
            res.setBody('{"message":"Access denied"}');
            return res;
        }
    }

    private class MockBadShapeCallout implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setBody('{"unexpected":"shape"}');
            return res;
        }
    }

    @IsTest
    static void generate_success_returnsText() {
        Test.setMock(HttpCalloutMock.class, new MockSuccessCallout());
        Test.startTest();
        String result = BedrockService.generate('You are a titler.', 'Log facts: SOQL 101 of 100', 64);
        Test.stopTest();
        Assert.areEqual('Too Many SOQL Queries', result);
    }

    @IsTest
    static void generate_multipleBlocks_concatenatesText() {
        Test.setMock(HttpCalloutMock.class, new MockMultiBlockCallout());
        Test.startTest();
        String result = BedrockService.generate(null, 'say hello world', null);
        Test.stopTest();
        Assert.areEqual('Hello World', result);
    }

    @IsTest
    static void generate_blankPrompt_throws() {
        Test.startTest();
        try {
            BedrockService.generate('system', '', 64);
            Assert.fail('Expected BedrockException');
        } catch (BedrockService.BedrockException e) {
            Assert.isNotNull(e.getMessage());
        }
        Test.stopTest();
    }

    @IsTest
    static void generate_httpError_throws() {
        Test.setMock(HttpCalloutMock.class, new MockErrorCallout());
        Test.startTest();
        try {
            BedrockService.generate('system', 'prompt', 64);
            Assert.fail('Expected BedrockException');
        } catch (BedrockService.BedrockException e) {
            Assert.isTrue(e.getMessage().contains('403'));
        }
        Test.stopTest();
    }

    @IsTest
    static void generate_badShape_throws() {
        Test.setMock(HttpCalloutMock.class, new MockBadShapeCallout());
        Test.startTest();
        try {
            BedrockService.generate('system', 'prompt', 64);
            Assert.fail('Expected BedrockException');
        } catch (BedrockService.BedrockException e) {
            Assert.isNotNull(e.getMessage());
        }
        Test.stopTest();
    }
}
