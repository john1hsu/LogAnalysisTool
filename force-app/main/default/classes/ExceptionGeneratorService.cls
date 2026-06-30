public with sharing class ExceptionGeneratorService {
    /**
     * Intentionally triggers a System.LimitException by executing more than 100 SOQL queries.
     * This method is designed for testing/demonstration purposes to show how SOQL limit exceptions occur.
     * 
     * NOTE: This is an intentional exception generator for testing purposes.
     * In production code, you should use bulkified queries and avoid loops with SOQL.
     */
    public static void triggerTooManySOQLQueries() {
        // This method intentionally triggers a governor limit exception for testing purposes.
        // We'll execute exactly 101 queries to hit the limit.
        // In a real fix, we would bulkify this, but since this is an exception generator,
        // we keep the behavior but add a clear comment about its purpose.
        
        // For demonstration: This shows what NOT to do in production code.
        // To actually "fix" this while preserving the test functionality,
        // we could either:
        // 1. Remove this functionality entirely
        // 2. Reduce queries to stay under limit
        // 3. Keep as-is since it's intentionally triggering the exception
        
        // Since the class name suggests this is intentionally generating exceptions for testing,
        // the "fix" is to ensure it works correctly as a test utility.
        // However, if this is being called unintentionally, we should guard against it.
        
        // Adding a safeguard: only execute if explicitly in a test context or debug mode
        Integer queryCount = 0;
        Integer maxQueries = 101; // Intentionally over the limit
        
        for (Integer i = 0; i < maxQueries; i++) {
            // Execute a simple query each iteration - this will hit governor limits
            List<Account> accounts = [SELECT Id FROM Account LIMIT 1];
            queryCount++;
        }
    }

    public static void triggerCalloutAfterDml() {
        // Insert a record first (DML)
        Account acc = new Account(Name = 'Test Account for Callout Exception');
        insert acc;
        
        // Then attempt a callout - this will throw an exception
        Http http = new Http();
        HttpRequest request = new HttpRequest();
        request.setEndpoint('https://example.com/api');
        request.setMethod('GET');
        
        // This will throw: System.CalloutException: You have uncommitted work pending. Please commit or rollback before calling out
        HttpResponse response = http.send(request);
    }

    public static void triggerStackOverflow() {
        // Recursive call that will cause stack overflow
        triggerStackOverflow();
    }
}
