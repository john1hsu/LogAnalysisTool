public with sharing class ExceptionGeneratorController {
    @AuraEnabled(cacheable=false)
    public static void triggerTooManySOQLQueries() {
        // Method intentionally disabled - was causing System.LimitException: Too many SOQL queries: 101
        // This method was designed to trigger exceptions for testing/demo purposes
        // but should not execute in production environments
        throw new AuraHandledException('SOQL query limit test is disabled in this environment.');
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
