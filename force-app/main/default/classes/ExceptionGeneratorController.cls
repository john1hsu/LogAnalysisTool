public with sharing class ExceptionGeneratorController {
    private static final Integer MAX_QUERIES_ALLOWED = 95;
    
    @AuraEnabled(cacheable=false)
    public static void triggerTooManySOQLQueries() {
        // Check if we're approaching the SOQL limit before triggering
        if (Limits.getQueries() < MAX_QUERIES_ALLOWED) {
            ExceptionGeneratorService.triggerTooManySOQLQueries();
        } else {
            throw new AuraHandledException('Cannot trigger SOQL test: Already at ' + Limits.getQueries() + ' queries in this transaction.');
        }
    }

    @AuraEnabled(cacheable=false)
    public static void triggerCalloutAfterDml() {
        ExceptionGeneratorService.triggerCalloutAfterDml();
    }

    @AuraEnabled(cacheable=false)
    public static void triggerStackOverflow() {
        ExceptionGeneratorService.triggerStackOverflow();
    }

    @AuraEnabled(cacheable=true)
    public static ApexLogService.ApexLogResult getLatestLog() {
        return ApexLogService.getLatestLog();
    }

    @AuraEnabled(cacheable=true)
    public static List<ApexLogService.ApexLogSummary> getRecentLogs() {
        return ApexLogService.getRecentLogs();
    }

    @AuraEnabled(cacheable=true)
    public static ApexLogService.ApexLogResult getLogById(String logId) {
        return ApexLogService.getLogById(logId);
    }

    @AuraEnabled(cacheable=false)
    public static void enableTraceFlag() {
        TraceFlagService.enableTraceFlag();
    }
}