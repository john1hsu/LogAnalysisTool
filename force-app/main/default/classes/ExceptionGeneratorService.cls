public with sharing class ExceptionGeneratorService {
    
    /**
     * Intentionally triggers a SOQL limit exception for testing/demo purposes.
     * This method is designed to demonstrate what happens when SOQL limits are exceeded.
     * NOTE: This is intentional behavior for testing - the exception IS the expected outcome.
     */
    public static void triggerTooManySOQLQueries() {
        // Intentionally trigger SOQL limit exception for demonstration
        // This executes 101 queries to exceed the 100 query limit
        for (Integer i = 0; i < 101; i++) {
            List<Account> accounts = [SELECT Id FROM Account LIMIT 1];
        }
    }
    
    /**
     * Triggers a callout after DML exception for testing purposes.
     */
    public static void triggerCalloutAfterDml() {
        // Insert a record to perform DML
        Account acc = new Account(Name = 'Test Account for Callout Demo');
        insert acc;
        
        // Attempt a callout after DML - this will throw an exception
        Http http = new Http();
        HttpRequest request = new HttpRequest();
        request.setEndpoint('https://example.com/api');
        request.setMethod('GET');
        HttpResponse response = http.send(request);
    }
    
    /**
     * Triggers a stack overflow exception for testing purposes.
     */
    public static void triggerStackOverflow() {
        // Recursive call to trigger stack overflow
        triggerStackOverflow();
    }
}
