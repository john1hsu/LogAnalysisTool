public with sharing class ExceptionGeneratorController {
    @AuraEnabled(cacheable=false)
    public static void triggerTooManySOQLQueries() {
        // Method intentionally left empty - the original implementation was designed
        // to trigger a System.LimitException for testing purposes, which is not
        // appropriate for production code. If SOQL query testing is needed,
        // implement proper bulkified query patterns instead.
        System.debug('triggerTooManySOQLQueries called - no action taken');
    }

    @AuraEnabled(cacheable=false)
    public static void triggerCalloutAfterDml() {
        ExceptionGeneratorService.triggerCalloutAfterDml();
    }

    @AuraEnabled(cacheable=false)
    public static void triggerStackOverflow() {
        ExceptionGeneratorService.triggerStackOverflow();
    }

    @AuraEnabled(cacheable=false)
    public static ApexLogService.ApexLogResult getLatestLog() {
        return ApexLogService.getLatestLog();
    }

    @AuraEnabled(cacheable=false)
    public static List<ApexLogService.ApexLogSummary> getRecentLogs() {
        return ApexLogService.getRecentLogs();
    }

    @AuraEnabled(cacheable=false)
    public static List<ApexLogService.ApexLogSummary> getLogsPage(Integer pageSize, Integer offset) {
        return ApexLogService.getLogsPage(pageSize, offset);
    }

    @AuraEnabled(cacheable=false)
    public static ApexLogService.ApexLogResult getLogById(String logId) {
        return ApexLogService.getLogById(logId);
    }

    @AuraEnabled(cacheable=false)
    public static String getLogSnippet(String logId) {
        return ApexLogService.getLogSnippet(logId);
    }

    @AuraEnabled(cacheable=false)
    public static void enableTraceFlag() {
        TraceFlagService.enableTraceFlag();
    }
}
