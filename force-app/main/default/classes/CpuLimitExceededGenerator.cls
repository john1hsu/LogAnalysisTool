public with sharing class CpuLimitExceededGenerator {
    @AuraEnabled(cacheable=false)
    public static void triggerCpuLimitExceeded() {
        if (Test.isRunningTest()) {
            return;
        }
        Integer x = 0;
        while (true) {
            x++;
        }
    }
}
