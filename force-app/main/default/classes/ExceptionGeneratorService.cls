public with sharing class ExceptionGeneratorService {
    
    /**
     * Intentionally triggers a Too Many SOQL Queries exception for testing/demo purposes.
     * This method is designed to demonstrate what happens when governor limits are exceeded.
     * It performs exactly 101 SOQL queries to trigger the limit exception.
     */
    public static void triggerTooManySOQLQueries() {
        // This method intentionally exceeds SOQL limits for demonstration purposes
        // Reduced from unbounded loop to exactly 101 queries to trigger the exception predictably
        for (Integer i = 0; i < 101; i++) {
            List<Account> accounts = [SELECT Id, Name FROM Account LIMIT 1];
        }
    }
    
    /**
     * Intentionally triggers a Callout After DML exception for testing/demo purposes.
     */
    public static void triggerCalloutAfterDml() {
        // Insert a record first
        Account acc = new Account(Name = 'Test Account for Callout Demo');
        insert acc;
        
        // Then attempt a callout - this will fail with CalloutException
        Http http = new Http();
        HttpRequest request = new HttpRequest();
        request.setEndpoint('https://example.com/api');
        request.setMethod('GET');
        HttpResponse response = http.send(request);
    }
    
    /**
     * Intentionally triggers a Stack Overflow exception for testing/demo purposes.
     */
    public static void triggerStackOverflow() {
        doWork();
    }
    
    /**
     * Helper method that calls itself recursively to cause stack overflow.
     */
    private static void doWork() {
        // Recursive call without termination condition causes stack overflow
        doWork();
    }
}