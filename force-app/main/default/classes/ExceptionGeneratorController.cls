public with sharing class ExceptionGeneratorController {
    @AuraEnabled(cacheable=false)
    public static void triggerTooManySOQLQueries() {
        // Method intentionally left empty - was previously used to generate
        // SOQL limit exceptions for testing/demo purposes.
        // Calling the service method that runs 101 SOQL queries is not
        // appropriate for production use.
        throw new AuraHandledException('This demo exception generator has been disabled to prevent governor limit violations.');
    }

    @AuraEnabled(cacheable=false)
    public static void triggerCalloutAfterDml() {
        // Method intentionally left empty - was previously used to generate
        // callout-after-DML exceptions for testing/demo purposes.
        throw new AuraHandledException('This demo exception generator has been disabled.');
    }

    @AuraEnabled(cacheable=false)
    public static void triggerStackOverflow() {
        // Method intentionally left empty - was previously used to generate
        // stack overflow exceptions for testing/demo purposes.
        throw new AuraHandledException('This demo exception generator has been disabled.');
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