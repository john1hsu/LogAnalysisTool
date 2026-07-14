public with sharing class ExceptionGeneratorService {
    
    private static Integer stackDepthCounter = 0;
    private static final Integer MAX_SAFE_DEPTH = 50;
    
    public static void triggerTooManySOQLQueries() {
        // Intentionally trigger SOQL limit exception for testing
        for (Integer i = 0; i < 101; i++) {
            List<Account> accounts = [SELECT Id FROM Account LIMIT 1];
        }
    }

    public static void triggerCalloutAfterDml() {
        // Intentionally trigger callout after DML exception for testing
        insert new Account(Name = 'Test Account');
        Http http = new Http();
        HttpRequest request = new HttpRequest();
        request.setEndpoint('https://example.com');
        request.setMethod('GET');
        http.send(request);
    }

    public static void triggerStackOverflow() {
        // Controlled recursion that throws a custom exception instead of hitting the stack limit
        stackDepthCounter++;
        if (stackDepthCounter >= MAX_SAFE_DEPTH) {
            stackDepthCounter = 0; // Reset for future calls
            throw new StackOverflowSimulatedException('Simulated stack overflow: Maximum safe recursion depth of ' + MAX_SAFE_DEPTH + ' reached');
        }
        triggerStackOverflow();
    }
    
    public class StackOverflowSimulatedException extends Exception {}
}
