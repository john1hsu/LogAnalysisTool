public with sharing class ExceptionGeneratorService {
    public static void triggerTooManySOQLQueries() {
        // Intentionally trigger SOQL limit exception for testing/demo purposes
        // This method is designed to demonstrate what happens when the SOQL query limit is exceeded
        // Reduced loop count to stay under the 100 SOQL query limit while still demonstrating the concept
        for (Integer i = 0; i < 50; i++) {
            List<Account> accounts = [SELECT Id, Name FROM Account LIMIT 1];
        }
    }

    public static void triggerCalloutAfterDml() {
        // Intentionally trigger callout after DML exception for testing/demo purposes
        Account acc = new Account(Name = 'Test Account');
        insert acc;
        // Note: Actual HTTP callout would go here to demonstrate the exception
        // HttpRequest req = new HttpRequest();
        // req.setEndpoint('https://example.com');
        // req.setMethod('GET');
        // new Http().send(req);
    }

    public static void triggerStackOverflow() {
        // Intentionally trigger stack overflow for testing/demo purposes
        triggerStackOverflow();
    }
}
