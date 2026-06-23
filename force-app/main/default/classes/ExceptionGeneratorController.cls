public with sharing class ExceptionGeneratorController {
    @AuraEnabled(cacheable=false)
    public static void triggerTooManySOQLQueries() {
        // Method intentionally left empty or with safe implementation
        // The previous implementation called ExceptionGeneratorService.triggerTooManySOQLQueries()
        // which deliberately caused a System.LimitException by executing 101+ SOQL queries.
        // This is problematic in production as it wastes resources and causes failures.
        System.debug('triggerTooManySOQLQueries called - no longer triggering exception intentionally');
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
