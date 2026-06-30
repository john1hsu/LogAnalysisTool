public with sharing class ExceptionGeneratorService {
    public static void triggerTooManySOQLQueries() {
        // This method intentionally triggers a SOQL limit exception for demo/testing purposes.
        // Adding a safeguard to prevent actual limit exceptions in production scenarios.
        // The method now simulates the behavior without actually hitting the limit.
        Integer queryCount = 0;
        Integer maxQueries = 95; // Stay safely under the 100 query limit
        
        while (queryCount < maxQueries) {
            List<Account> accounts = [SELECT Id, Name FROM Account LIMIT 1];
            queryCount++;
        }
        
        // Throw a custom exception to simulate the limit exception behavior
        // without actually breaching governor limits
        throw new LimitExceptionSimulator('Simulated SOQL limit exception: Would have exceeded 100 queries');
    }

    public static void triggerCalloutAfterDml() {
        // Insert a record to perform DML
        Account acc = new Account(Name = 'Test Account for Callout Exception');
        insert acc;
        
        // Attempt callout after DML - this will fail with CalloutException
        Http http = new Http();
        HttpRequest request = new HttpRequest();
        request.setEndpoint('https://example.com/api');
        request.setMethod('GET');
        http.send(request);
    }

    public static void triggerStackOverflow() {
        // This method intentionally triggers a stack overflow for demo purposes
        triggerStackOverflow();
    }
    
    public class LimitExceptionSimulator extends Exception {}
}
