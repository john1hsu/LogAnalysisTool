public with sharing class ExceptionGeneratorController {
    @AuraEnabled(cacheable=false)
    public static void triggerCpuLimitExceeded() {
        ExceptionGeneratorService.triggerCpuLimitExceeded();
    }

    @AuraEnabled(cacheable=false)
    public static void triggerTooManySOQLQueries() {
        ExceptionGeneratorService.triggerTooManySOQLQueries();
    }

    @AuraEnabled(cacheable=false)
    public static ApexLogService.ApexLogResult getLatestLog() {
        return ApexLogService.getLatestLog();
    }

    @AuraEnabled(cacheable=false)
    public static void enableTraceFlag() {
        TraceFlagService.enableTraceFlag();
    }
}
