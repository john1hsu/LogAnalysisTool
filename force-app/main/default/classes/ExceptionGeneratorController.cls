public with sharing class ExceptionGeneratorController {
    @AuraEnabled(cacheable=false)
    public static void triggerTooManySOQLQueries() {
        ExceptionGeneratorService.triggerTooManySOQLQueries();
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
    public static List<ApexLogService.ApexLogSummary> getLogsPage(
        Integer pageSize,
        Integer offset
    ) {
        return ApexLogService.getLogsPage(pageSize, offset);
    }

    @AuraEnabled(cacheable=false)
    public static ApexLogService.ApexLogResult getLogById(String logId) {
        return ApexLogService.getLogById(logId);
    }

    @AuraEnabled(cacheable=false)
    public static ApexLogService.ApexLogAnalysisResult getLogForAnalysis(
        String logId
    ) {
        return ApexLogService.getLogForAnalysis(logId);
    }

    @AuraEnabled(cacheable=false)
    public static ApexLogService.ApexLogResult getFullLog(String logId) {
        return ApexLogService.getFullLog(logId);
    }

    @AuraEnabled(cacheable=false)
    public static ApexLogService.ApexLogSnippet getLogSnippet(String logId) {
        return ApexLogService.getLogSnippet(logId);
    }

    @AuraEnabled(cacheable=false)
    public static void enableTraceFlag() {
        TraceFlagService.enableTraceFlag();
    }
}
