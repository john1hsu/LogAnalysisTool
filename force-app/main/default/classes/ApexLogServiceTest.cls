@IsTest
private class ApexLogServiceTest {
    private static final String FAKE_LOG_ID = '07L000000000001AAA';

    /**
     * Records the Range header it was asked for, so tests can assert which byte
     * window the service actually requested. The previous mock ignored the request
     * entirely, which is why the head-only bug went unnoticed.
     */
    private class RangeCapturingMock implements HttpCalloutMock {
        public String lastRange;
        private String body;

        public RangeCapturingMock(String body) {
            this.body = body;
        }

        public HttpResponse respond(HttpRequest req) {
            this.lastRange = req.getHeader('Range');
            HttpResponse res = new HttpResponse();
            res.setStatusCode(206);
            res.setBody(this.body);
            return res;
        }
    }

    /** Simulates an endpoint that ignores Range and returns the whole body. */
    private class IgnoresRangeMock implements HttpCalloutMock {
        private String body;

        public IgnoresRangeMock(String body) {
            this.body = body;
        }

        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setBody(this.body);
            return res;
        }
    }

    private class ErrorMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(404);
            res.setBody('Not Found');
            return res;
        }
    }

    @IsTest
    static void fetchTail_requestsTrailingBytes_notLeadingBytes() {
        RangeCapturingMock mock = new RangeCapturingMock('tail-content');
        Test.setMock(HttpCalloutMock.class, mock);

        Test.startTest();
        ApexLogService.fetchTail(FAKE_LOG_ID, 100000, 40000);
        Test.stopTest();

        Assert.areEqual(
            'bytes=60000-99999',
            mock.lastRange,
            'The tail window must start 40000 bytes from the end, not at byte 0'
        );
    }

    @IsTest
    static void fetchHead_requestsLeadingBytes() {
        RangeCapturingMock mock = new RangeCapturingMock('head-content');
        Test.setMock(HttpCalloutMock.class, mock);

        Test.startTest();
        ApexLogService.fetchHead(FAKE_LOG_ID, 20000);
        Test.stopTest();

        Assert.areEqual(
            'bytes=0-19999',
            mock.lastRange,
            'Head window should start at byte 0'
        );
    }

    @IsTest
    static void tailStartByte_clampsToZeroWhenWindowExceedsLog() {
        Assert.areEqual(
            0,
            ApexLogService.tailStartByte(500, 40000),
            'A window larger than the log should start at byte 0, never negative'
        );
        Assert.areEqual(
            60,
            ApexLogService.tailStartByte(100, 40),
            'Tail start should be totalBytes minus the window size'
        );
    }

    @IsTest
    static void fetchTail_keepsTailWhenEndpointIgnoresRange() {
        Test.setMock(
            HttpCalloutMock.class,
            new IgnoresRangeMock('AAAAABBBBBCCCCC')
        );

        Test.startTest();
        String result = ApexLogService.fetchTail(FAKE_LOG_ID, 15, 5);
        Test.stopTest();

        Assert.areEqual(
            'CCCCC',
            result,
            'When Range is ignored the service must still keep the tail of the body'
        );
    }

    @IsTest
    static void fetchHead_trimsToRequestedSizeWhenEndpointIgnoresRange() {
        Test.setMock(
            HttpCalloutMock.class,
            new IgnoresRangeMock('AAAAABBBBBCCCCC')
        );

        Test.startTest();
        String result = ApexLogService.fetchHead(FAKE_LOG_ID, 5);
        Test.stopTest();

        Assert.areEqual(
            'AAAAA',
            result,
            'Head fetch should be capped at the requested byte count'
        );
    }

    @IsTest
    static void fetchRange_nonSuccessStatus_throwsAuraHandledException() {
        Test.setMock(HttpCalloutMock.class, new ErrorMock());

        Test.startTest();
        try {
            ApexLogService.fetchHead(FAKE_LOG_ID, 100);
            Assert.fail('Expected AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e.getMessage(), 'Expected exception message');
        }
        Test.stopTest();
    }

    @IsTest
    static void trimLeadingPartialLine_dropsPartialFirstLine() {
        Assert.areEqual(
            'second\nthird',
            ApexLogService.trimLeadingPartialLine(
                'ial first line\nsecond\nthird'
            ),
            'A tail window starting mid-line must discard that partial line'
        );
    }

    @IsTest
    static void trimLeadingPartialLine_noNewline_returnsInput() {
        Assert.areEqual(
            'single fragment',
            ApexLogService.trimLeadingPartialLine('single fragment'),
            'Nothing to trim when the chunk has no line break'
        );
    }

    @IsTest
    static void trimTrailingPartialLine_dropsPartialLastLine() {
        Assert.areEqual(
            'first\nsecond',
            ApexLogService.trimTrailingPartialLine(
                'first\nsecond\npartial tai'
            ),
            'A head window ending mid-line must discard that partial line'
        );
    }

    @IsTest
    static void trimTrailingPartialLine_noNewline_returnsInput() {
        Assert.areEqual(
            'single fragment',
            ApexLogService.trimTrailingPartialLine('single fragment'),
            'Nothing to trim when the chunk has no line break'
        );
    }

    @IsTest
    static void extractErrorLines_keepsOnlyErrorEvents() {
        String log = String.join(
            new List<String>{
                '10:00:00.1 (1)|CODE_UNIT_STARTED|[EXTERNAL]|MyController.run',
                '10:00:00.2 (2)|METHOD_ENTRY|[10]|MyService.doWork',
                '10:00:00.3 (3)|USER_DEBUG|[12]|DEBUG|noise',
                '10:00:01.0 (9)|FATAL_ERROR|System.LimitException: Too many SOQL queries: 101',
                '10:00:01.1 (9)|LIMIT_USAGE_FOR_NS|(default)|SOQL queries: 101 out of 100'
            },
            '\n'
        );

        String result = ApexLogService.extractErrorLines(log);

        Assert.isTrue(
            result.contains('FATAL_ERROR'),
            'FATAL_ERROR line should be kept'
        );
        Assert.isTrue(
            result.contains('LIMIT_USAGE_FOR_NS'),
            'LIMIT_USAGE_FOR_NS line should be kept'
        );
        Assert.isFalse(
            result.contains('USER_DEBUG'),
            'Noise lines should be dropped'
        );
        Assert.isFalse(
            result.contains('METHOD_ENTRY'),
            'Noise lines should be dropped'
        );
        Assert.areEqual(
            2,
            result.split('\n').size(),
            'Only the two error lines should remain'
        );
    }

    @IsTest
    static void extractErrorLines_cleanLog_returnsBlank() {
        String log =
            '10:00:00.1 (1)|CODE_UNIT_STARTED|[EXTERNAL]|MyController.run\n' +
            '10:00:00.2 (2)|CODE_UNIT_FINISHED|MyController.run';

        Assert.isTrue(
            String.isBlank(ApexLogService.extractErrorLines(log)),
            'A log with no error events should produce no error lines'
        );
    }

    @IsTest
    static void extractErrorLines_matchesExceptionTypes() {
        String log = 'x|EXCEPTION_THROWN|[42]|System.NullPointerException: null object';

        Assert.areEqual(
            log,
            ApexLogService.extractErrorLines(log),
            'Exception lines should be retained'
        );
    }

    @IsTest
    static void extractErrorLines_keepsStackFrames() {
        String log = String.join(
            new List<String>{
                '10:00:00.3 (3)|USER_DEBUG|[12]|DEBUG|noise',
                '10:00:01.0 (9)|FATAL_ERROR|System.LimitException: Too many SOQL queries: 101',
                '',
                'Class.MyService.doWork: line 42, column 1',
                'Class.MyController.run: line 10, column 1'
            },
            '\n'
        );

        String result = ApexLogService.extractErrorLines(log);

        Assert.isTrue(
            result.contains('Class.MyService.doWork: line 42, column 1'),
            'Stack frames must survive filtering or the stack trace is lost'
        );
        Assert.isTrue(
            result.contains('Class.MyController.run: line 10, column 1'),
            'Every stack frame should be kept'
        );
        Assert.isFalse(
            result.contains('USER_DEBUG'),
            'Noise lines should still be dropped'
        );
    }

    @IsTest
    static void extractClassNames_excludesStandardNamespaces() {
        String log = String.join(
            new List<String>{
                '10:00:00.1 (1)|CODE_UNIT_STARTED|[EXTERNAL]|MyController.run',
                '10:00:00.2 (2)|METHOD_ENTRY|[10]|MyService.doWork',
                '10:00:00.3 (3)|METHOD_ENTRY|[11]|Database.query',
                '10:00:01.0 (9)|FATAL_ERROR|System.LimitException: Too many SOQL queries: 101'
            },
            '\n'
        );

        List<String> names = ApexLogService.extractClassNames(log);

        Assert.areEqual(
            new List<String>{ 'MyController', 'MyService' },
            names,
            'Only real Apex classes should be returned, sorted'
        );
    }

    @IsTest
    static void extractClassNames_readsStackFrames() {
        String log =
            '10:00:01.0 (9)|FATAL_ERROR|System.LimitException: Too many SOQL queries: 101\n' +
            'Class.MyService.doWork: line 42, column 1';

        List<String> names = ApexLogService.extractClassNames(log);

        Assert.areEqual(
            new List<String>{ 'MyService' },
            names,
            'Class names should be recovered from stack frames'
        );
    }

    @IsTest
    static void extractClassNames_systemOnlyLog_returnsEmpty() {
        String log = 'x|FATAL_ERROR|System.LimitException: Too many SOQL queries: 101';

        Assert.isTrue(
            ApexLogService.extractClassNames(log).isEmpty(),
            'A log naming only System must not report System as a fixable class'
        );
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

    @IsTest
    static void getRecentLogs_noLogs_throwsAuraHandledException() {
        Test.startTest();
        try {
            ApexLogService.getRecentLogs();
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
            ApexLogService.getLogById('000000000000000AAA');
            Assert.fail('Expected AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e.getMessage(), 'Expected exception message');
        }
        Test.stopTest();
    }

    @IsTest
    static void getLogForAnalysis_notFound_throwsAuraHandledException() {
        Test.startTest();
        try {
            ApexLogService.getLogForAnalysis('000000000000000AAA');
            Assert.fail('Expected AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e.getMessage(), 'Expected exception message');
        }
        Test.stopTest();
    }

    @IsTest
    static void getFullLog_notFound_throwsAuraHandledException() {
        Test.startTest();
        try {
            ApexLogService.getFullLog('000000000000000AAA');
            Assert.fail('Expected AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e.getMessage(), 'Expected exception message');
        }
        Test.stopTest();
    }

    @IsTest
    static void getLogSnippet_notFound_throwsAuraHandledException() {
        Test.startTest();
        try {
            ApexLogService.getLogSnippet('000000000000000AAA');
            Assert.fail('Expected AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e.getMessage(), 'Expected exception message');
        }
        Test.stopTest();
    }

    @IsTest
    static void getLogsPage_noLogs_returnsEmptyList() {
        Test.startTest();
        List<ApexLogService.ApexLogSummary> result = ApexLogService.getLogsPage(
            10,
            0
        );
        Test.stopTest();

        Assert.isTrue(
            result.isEmpty(),
            'Paging should return an empty list rather than throwing'
        );
    }
}
