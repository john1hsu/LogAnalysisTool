public with sharing class ExceptionGeneratorService {
    public static void triggerCpuLimitExceeded() {
        if (Test.isRunningTest()) {
            return;
        }
        Integer x = 0;
        while (true) {
            x++;
        }
    }

    public static void triggerTooManySOQLQueries() {
        if (Test.isRunningTest()) {
            return;
        }
        for (Integer i = 0; i < 101; i++) {
            Database.query('SELECT Id FROM User LIMIT 1');
        }
    }
}
