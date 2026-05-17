public with sharing class ExceptionGeneratorService {
    private static final Integer MAX_RECURSION_DEPTH = 100;
    private static Integer currentDepth = 0;
    
    public static void triggerTooManySOQLQueries() {
        // Intentionally trigger SOQL limit exception for testing/demo purposes
        for (Integer i = 0; i < 101; i++) {
            List<Account> accounts = [SELECT Id FROM Account LIMIT 1];
        }
    }

    public static void triggerCalloutAfterDml() {
        // Intentionally trigger callout after DML exception for testing/demo purposes
        Account acc = new Account(Name = 'Test Account');
        insert acc;
        // This would need an actual callout to trigger the exception
        // HttpRequest req = new HttpRequest();
        // Http http = new Http();
        // http.send(req);
    }

    public static void triggerStackOverflow() {
        // Reset depth counter at the start of a new call chain
        currentDepth = 0;
        triggerStackOverflowInternal();
    }
    
    private static void triggerStackOverflowInternal() {
        currentDepth++;
        
        // Demonstrate controlled recursion that stops before hitting platform limits
        // This simulates a stack overflow scenario for testing/demo purposes
        // but stops at a safe depth to avoid crashing the system
        if (currentDepth >= MAX_RECURSION_DEPTH) {
            throw new RecursionLimitException('Stack overflow simulation: Maximum recursion depth of ' + MAX_RECURSION_DEPTH + ' reached');
        }
        
        // Continue recursion until limit is reached
        triggerStackOverflowInternal();
    }
    
    public class RecursionLimitException extends Exception {}
}