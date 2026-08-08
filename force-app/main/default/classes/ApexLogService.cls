public with sharing class ApexLogService {
    private static final String LOG_BODY_ENDPOINT = 'callout:LogAnalysisToolAPI/services/data/v66.0/tooling/sobjects/ApexLog/';
    private static final Integer MAX_LOG_LENGTH = 5000000;

    // Byte windows. Salesforce writes FATAL_ERROR / EXCEPTION_THROWN /
    // LIMIT_USAGE_FOR_NS at the END of a debug log, so anything that needs to see
    // a failure must read the tail rather than the head.
    private static final Integer VIEW_WINDOW_BYTES = 50000;
    private static final Integer ANALYSIS_HEAD_BYTES = 20000;
    private static final Integer ANALYSIS_TAIL_BYTES = 40000;
    private static final Integer SNIPPET_HEAD_BYTES = 1000;
    private static final Integer SNIPPET_TAIL_BYTES = 2000;
    private static final Integer FULL_LOG_MAX_BYTES = 2000000;
    private static final Integer FULL_LOG_CHUNK_BYTES = 500000;

    // Above this size the analysis window is reduced to error lines only, to keep
    // Bedrock token cost down. Mirrors the old client-side MAX_FULL_LOG_CHARS.
    private static final Integer ANALYSIS_FILTER_THRESHOLD = 12000;

    private static final Pattern ERROR_PATTERN = Pattern.compile(
        'EXCEPTION_THROWN|FATAL_ERROR|LIMIT_USAGE_FOR_NS|SOQL_EXECUTE_BEGIN.*Too many|' +
            'System\\.LimitException|System\\.CalloutException|System\\.DmlException|' +
            'System\\.NullPointerException|System\\.QueryException|Caused by|' +
            'EXECUTION_FINISHED.*EXCEPTION|CODE_UNIT_FINISHED.*EXCEPTION|' +
            // Stack frames sit on their own physical lines after a FATAL_ERROR and
            // would otherwise be dropped, taking the whole stack trace with them.
            ': line \\d+, column \\d+'
    );

    // Class names appear either in log event fields (|MyClass.myMethod) or in
    // stack frames (Class.MyClass.myMethod: line 5, column 1).
    private static final Pattern EVENT_CLASS_PATTERN = Pattern.compile(
        '\\|([A-Z][A-Za-z0-9_]*)\\.[A-Za-z0-9_<]'
    );
    private static final Pattern STACK_CLASS_PATTERN = Pattern.compile(
        'Class\\.([A-Z][A-Za-z0-9_]*)\\.'
    );

    // Standard namespaces and system types that look like class names but have no
    // .cls file. Without this, a filtered log yields only 'System' from lines like
    // FATAL_ERROR|System.LimitException, and the fix workflow finds nothing on disk.
    private static final Set<String> NON_CLASS_NAMES = new Set<String>{
        'System',
        'Database',
        'Schema',
        'Test',
        'Trigger',
        'Messaging',
        'Limits',
        'UserInfo',
        'ConnectApi',
        'Approval',
        'Auth',
        'Cache',
        'Canvas',
        'Crypto',
        'EncodingUtil',
        'Flow',
        'Http',
        'HttpRequest',
        'HttpResponse',
        'JSON',
        'Metadata',
        'Network',
        'Package',
        'Process',
        'QuickAction',
        'Reports',
        'Search',
        'Site',
        'Wave',
        'Address',
        'Location',
        'Matcher',
        'Pattern',
        'Savepoint',
        'SObject',
        'Blob',
        'Boolean',
        'Date',
        'Datetime',
        'Decimal',
        'Double',
        'Exception',
        'Id',
        'Integer',
        'Long',
        'Math',
        'String',
        'Time',
        'Type',
        'Url',
        'Version',
        'Label',
        'AnonymousBlock'
    };

    public class ApexLogSummary {
        @AuraEnabled
        public String logId;
        @AuraEnabled
        public String logUser;
        @AuraEnabled
        public Datetime logDate;
        @AuraEnabled
        public String operation;
        @AuraEnabled
        public Integer logLength;
    }

    public class ApexLogResult {
        @AuraEnabled
        public String logId;
        @AuraEnabled
        public String logUser;
        @AuraEnabled
        public Datetime logDate;
        @AuraEnabled
        public String logBody;
        @AuraEnabled
        public Integer logLength;
        @AuraEnabled
        public Integer bytesFetched;
        @AuraEnabled
        public Boolean isTruncated;
    }

    /**
     * The slice of a log sent to Bedrock. logContent is a head + tail window
     * (optionally reduced to error lines only), never the raw first N bytes.
     */
    public class ApexLogAnalysisResult {
        @AuraEnabled
        public String logId;
        @AuraEnabled
        public String logUser;
        @AuraEnabled
        public Datetime logDate;
        @AuraEnabled
        public String logContent;
        @AuraEnabled
        public Integer logLength;
        @AuraEnabled
        public Boolean isTruncated;
        @AuraEnabled
        public Boolean isFiltered;
        @AuraEnabled
        public Boolean hasErrorLines;
        @AuraEnabled
        public List<String> classNames;
    }

    /**
     * Head bytes for titling plus a server-computed fatal-error verdict derived
     * from the tail. Callers must not scan head for FATAL_ERROR — it is not there.
     */
    public class ApexLogSnippet {
        @AuraEnabled
        public String head;
        @AuraEnabled
        public Boolean hasFatalError;
        @AuraEnabled
        public String fatalMessage;
    }

    public static List<ApexLogSummary> getRecentLogs() {
        List<ApexLog> logs = [
            SELECT Id, LogUser.Name, LastModifiedDate, Operation, LogLength
            FROM ApexLog
            WHERE
                LogUser.Id = :UserInfo.getUserId()
                AND LogLength < :MAX_LOG_LENGTH
            ORDER BY LastModifiedDate DESC
            LIMIT 3
        ];
        if (logs.isEmpty()) {
            throw new AuraHandledException(
                'No matching Apex logs found. Logs may be too large (>5MB) or Debug Logs may not be enabled. Enable Debug Logs in Setup → Debug Logs, then trigger an error first.'
            );
        }
        return toSummaries(logs);
    }

    /**
     * Returns a page of the current user's Apex logs ordered by most recent.
     * Returns an empty list (not an exception) when no logs are found, so the
     * caller can distinguish "first page, nothing yet" from an error.
     */
    public static List<ApexLogSummary> getLogsPage(
        Integer pageSize,
        Integer offset
    ) {
        List<ApexLog> logs = [
            SELECT Id, LogUser.Name, LastModifiedDate, Operation, LogLength
            FROM ApexLog
            WHERE
                LogUser.Id = :UserInfo.getUserId()
                AND LogLength < :MAX_LOG_LENGTH
            ORDER BY LastModifiedDate DESC
            LIMIT :pageSize
            OFFSET :offset
        ];
        return toSummaries(logs);
    }

    public static ApexLogResult getLogById(String logId) {
        return fetchLogBody(queryLog(logId));
    }

    public static ApexLogResult getLatestLog() {
        List<ApexLog> logs = [
            SELECT Id, LogUser.Name, LastModifiedDate, LogLength
            FROM ApexLog
            WHERE
                LogUser.Id = :UserInfo.getUserId()
                AND LogLength < :MAX_LOG_LENGTH
            ORDER BY LastModifiedDate DESC
            LIMIT 1
        ];
        if (logs.isEmpty()) {
            throw new AuraHandledException(
                'No matching Apex logs found. Logs may be too large (>5MB) or Debug Logs may not be enabled. Enable Debug Logs in Setup → Debug Logs, then trigger an error first.'
            );
        }
        return fetchLogBody(logs[0]);
    }

    /**
     * Builds the payload for AI analysis: a head window (entry points and code
     * units) joined to a tail window (the exception and limit usage). Reading only
     * the head means the exception is never seen on any log larger than the window.
     */
    public static ApexLogAnalysisResult getLogForAnalysis(String logId) {
        ApexLog log = queryLog(logId);
        Integer total = log.LogLength;

        ApexLogAnalysisResult result = new ApexLogAnalysisResult();
        result.logId = log.Id;
        result.logUser = log.LogUser.Name;
        result.logDate = log.LastModifiedDate;
        result.logLength = total;

        String window;
        if (total <= ANALYSIS_HEAD_BYTES + ANALYSIS_TAIL_BYTES) {
            window = fetchHead(log.Id, total);
            result.isTruncated = false;
        } else {
            String head = trimTrailingPartialLine(
                fetchHead(log.Id, ANALYSIS_HEAD_BYTES)
            );
            String tail = trimLeadingPartialLine(
                fetchTail(log.Id, total, ANALYSIS_TAIL_BYTES)
            );
            Integer omitted = total - ANALYSIS_HEAD_BYTES - ANALYSIS_TAIL_BYTES;
            window =
                head +
                '\n\n... [' +
                omitted +
                ' bytes omitted from the middle of the log] ...\n\n' +
                tail;
            result.isTruncated = true;
        }

        // Read class names from the whole window: the code units that name them are
        // in the head, and error-line filtering below would throw those lines away.
        result.classNames = extractClassNames(window);

        String errorLines = extractErrorLines(window);
        result.hasErrorLines = String.isNotBlank(errorLines);

        if (
            window.length() > ANALYSIS_FILTER_THRESHOLD && result.hasErrorLines
        ) {
            result.logContent = errorLines;
            result.isFiltered = true;
        } else {
            result.logContent = window;
            result.isFiltered = false;
        }
        return result;
    }

    /**
     * Fetches the whole log in contiguous chunks, capped to stay within the Apex
     * heap limit. isTruncated reports whether the cap was hit so the caller can
     * avoid presenting a partial log as complete.
     */
    public static ApexLogResult getFullLog(String logId) {
        ApexLog log = queryLog(logId);
        Integer total = log.LogLength;
        Integer cap = Math.min(total, FULL_LOG_MAX_BYTES);

        List<String> chunks = new List<String>();
        Integer position = 0;
        while (position < cap) {
            Integer endByte =
                Math.min(position + FULL_LOG_CHUNK_BYTES, cap) - 1;
            // Chunks are contiguous, so no partial-line trimming is needed here.
            chunks.add(
                fetchRange(log.Id, position, endByte)
                    .left(endByte - position + 1)
            );
            position = endByte + 1;
        }

        ApexLogResult result = new ApexLogResult();
        result.logId = log.Id;
        result.logUser = log.LogUser.Name;
        result.logDate = log.LastModifiedDate;
        result.logBody = String.join(chunks, '');
        result.logLength = total;
        result.bytesFetched = cap;
        result.isTruncated = cap < total;
        return result;
    }

    public static ApexLogSnippet getLogSnippet(String logId) {
        ApexLog log = queryLog(logId);
        Integer total = log.LogLength;

        ApexLogSnippet snippet = new ApexLogSnippet();
        snippet.head = fetchHead(log.Id, Math.min(total, SNIPPET_HEAD_BYTES));
        snippet.hasFatalError = false;
        snippet.fatalMessage = '';

        // A FATAL_ERROR is emitted at the end of the log, so classify from the tail.
        String tail = total <= SNIPPET_HEAD_BYTES
            ? snippet.head
            : trimLeadingPartialLine(
                  fetchTail(log.Id, total, SNIPPET_TAIL_BYTES)
              );

        for (String line : tail.split('\n')) {
            if (line.contains('FATAL_ERROR')) {
                snippet.hasFatalError = true;
                List<String> parts = line.split('\\|');
                snippet.fatalMessage = parts[parts.size() - 1].trim();
            }
        }
        return snippet;
    }

    private static List<ApexLogSummary> toSummaries(List<ApexLog> logs) {
        List<ApexLogSummary> summaries = new List<ApexLogSummary>();
        for (ApexLog log : logs) {
            ApexLogSummary s = new ApexLogSummary();
            s.logId = log.Id;
            s.logUser = log.LogUser.Name;
            s.logDate = log.LastModifiedDate;
            s.operation = log.Operation;
            s.logLength = log.LogLength;
            summaries.add(s);
        }
        return summaries;
    }

    private static ApexLog queryLog(String logId) {
        List<ApexLog> logs = [
            SELECT Id, LogUser.Name, LastModifiedDate, LogLength
            FROM ApexLog
            WHERE
                Id = :logId
                AND LogUser.Id = :UserInfo.getUserId()
                AND LogLength < :MAX_LOG_LENGTH
            LIMIT 1
        ];
        if (logs.isEmpty()) {
            throw new AuraHandledException('Log not found or access denied.');
        }
        return logs[0];
    }

    private static ApexLogResult fetchLogBody(ApexLog log) {
        Integer total = log.LogLength;
        Integer bytes = Math.min(total, VIEW_WINDOW_BYTES);

        ApexLogResult result = new ApexLogResult();
        result.logId = log.Id;
        result.logUser = log.LogUser.Name;
        result.logDate = log.LastModifiedDate;
        // The viewer reads chronologically, so the head window is correct here.
        result.logBody = fetchHead(log.Id, bytes);
        result.logLength = total;
        result.bytesFetched = bytes;
        result.isTruncated = bytes < total;
        return result;
    }

    @TestVisible
    private static String fetchHead(String logId, Integer byteCount) {
        Integer count = Math.max(byteCount, 1);
        return fetchRange(logId, 0, count - 1).left(count);
    }

    @TestVisible
    private static String fetchTail(
        String logId,
        Integer totalBytes,
        Integer byteCount
    ) {
        Integer count = Math.min(byteCount, totalBytes);
        // Defensive right(): if the endpoint ignored Range and returned the whole
        // body, keep the tail rather than silently reintroducing the head-only bug.
        return fetchRange(
                logId,
                tailStartByte(totalBytes, byteCount),
                totalBytes - 1
            )
            .right(count);
    }

    /** First byte of the trailing byteCount window, clamped to the start of the log. */
    @TestVisible
    private static Integer tailStartByte(
        Integer totalBytes,
        Integer byteCount
    ) {
        return Math.max(totalBytes - byteCount, 0);
    }

    private static String fetchRange(
        String logId,
        Integer startByte,
        Integer endByte
    ) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint(LOG_BODY_ENDPOINT + logId + '/Body/');
        req.setMethod('GET');
        req.setHeader('Range', 'bytes=' + startByte + '-' + endByte);

        HttpResponse res;
        try {
            res = new Http().send(req);
        } catch (CalloutException e) {
            throw new AuraHandledException(
                'Callout failed: ' +
                    e.getMessage() +
                    '. Ensure the Named Credential "LogAnalysisToolAPI" is configured and authenticated in Setup → Named Credentials.'
            );
        }

        if (res.getStatusCode() != 200 && res.getStatusCode() != 206) {
            throw new AuraHandledException(
                'Failed to retrieve log body (HTTP ' +
                    res.getStatusCode() +
                    '): ' +
                    res.getBody()
            );
        }
        return res.getBody();
    }

    /** Drops the trailing partial line left by cutting at an arbitrary byte offset. */
    @TestVisible
    private static String trimTrailingPartialLine(String chunk) {
        Integer lastBreak = chunk.lastIndexOf('\n');
        return lastBreak > 0 ? chunk.left(lastBreak) : chunk;
    }

    /** Drops the leading partial line left by starting at an arbitrary byte offset. */
    @TestVisible
    private static String trimLeadingPartialLine(String chunk) {
        Integer firstBreak = chunk.indexOf('\n');
        return firstBreak >= 0 ? chunk.substring(firstBreak + 1) : chunk;
    }

    @TestVisible
    private static String extractErrorLines(String logBody) {
        List<String> matched = new List<String>();
        for (String line : logBody.split('\n')) {
            if (ERROR_PATTERN.matcher(line).find()) {
                matched.add(line);
            }
        }
        return String.join(matched, '\n');
    }

    /** Apex class names referenced by the log, excluding standard namespaces. */
    @TestVisible
    private static List<String> extractClassNames(String logBody) {
        Set<String> names = new Set<String>();
        for (String line : logBody.split('\n')) {
            Matcher eventMatcher = EVENT_CLASS_PATTERN.matcher(line);
            while (eventMatcher.find()) {
                names.add(eventMatcher.group(1));
            }
            Matcher stackMatcher = STACK_CLASS_PATTERN.matcher(line);
            while (stackMatcher.find()) {
                names.add(stackMatcher.group(1));
            }
        }
        names.removeAll(NON_CLASS_NAMES);
        List<String> result = new List<String>(names);
        result.sort();
        return result;
    }
}
