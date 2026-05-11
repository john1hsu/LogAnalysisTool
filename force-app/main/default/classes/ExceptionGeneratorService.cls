public with sharing class ExceptionGeneratorService {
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
        triggerStackOverflow();
    }
}
