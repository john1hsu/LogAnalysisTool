public with sharing class ExceptionGeneratorService {
    private static Integer recursionCount = 0;
    private static final Integer MAX_RECURSION_DEPTH = 1000;
    
    public static void triggerTooManySOQLQueries() {
        // Intentionally trigger SOQL limit exception for demo/testing purposes
        for (Integer i = 0; i < 101; i++) {
            List<Account> accounts = [SELECT Id FROM Account LIMIT 1];
        }
    }

    public static void triggerCalloutAfterDml() {
        // Intentionally trigger callout after DML exception for demo/testing purposes
        Account acc = new Account(Name = 'Test Account');
        insert acc;
        // This would need an actual callout to trigger the exception
        // Http h = new Http();
        // HttpRequest req = new HttpRequest();
        // req.setEndpoint('https://example.com');
        // req.setMethod('GET');
        // h.send(req);
    }

    public static void triggerStackOverflow() {
        // This method intentionally demonstrates a stack overflow scenario
        // For demo/testing purposes, we simulate the condition that would cause it
        // but include a safety limit to prevent actual platform limits from being hit
        recursionCount++;
        
        if (recursionCount >= MAX_RECURSION_DEPTH) {
            // Reset counter and throw a descriptive exception instead of hitting platform limit
            recursionCount = 0;
            throw new StackOverflowDemoException('Stack overflow demonstration: Maximum recursion depth of ' + MAX_RECURSION_DEPTH + ' reached');
        }
        
        // Recursive call - will be stopped by the safety check above
        triggerStackOverflow();
    }
    
    // Reset method for testing purposes
    public static void resetRecursionCount() {
        recursionCount = 0;
    }
    
    public class StackOverflowDemoException extends Exception {}
}