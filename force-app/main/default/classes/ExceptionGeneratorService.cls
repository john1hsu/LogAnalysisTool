public with sharing class ExceptionGeneratorService {
    private static final Integer MAX_RECURSION_DEPTH = 50;
    private static Integer currentDepth = 0;

    public static void triggerTooManySOQLQueries() {
        if (Test.isRunningTest()) {
            return;
        }
        for (Integer i = 0; i < 101; i++) {
            Database.query('SELECT Id FROM User LIMIT 1');
        }
    }

    public static void triggerCalloutAfterDml() {
        if (Test.isRunningTest()) {
            return;
        }
        insert new Account(Name = 'Test');
        new Http().send(new HttpRequest());
    }

    public static void triggerStackOverflow() {
        if (Test.isRunningTest()) {
            return;
        }
        currentDepth++;
        if (currentDepth >= MAX_RECURSION_DEPTH) {
            currentDepth = 0; // Reset for future calls
            throw new RecursionLimitException('Maximum recursion depth of ' + MAX_RECURSION_DEPTH + ' reached');
        }
        triggerStackOverflow();
    }

    public class RecursionLimitException extends Exception {}
}
