public with sharing class ExceptionGeneratorService {
    private static Integer recursionCount = 0;
    private static final Integer MAX_RECURSION_DEPTH = 1000;
    
    public static void triggerTooManySOQLQueries() {
        // Intentionally trigger SOQL limit exception for demonstration
        for (Integer i = 0; i < 101; i++) {
            List<Account> accounts = [SELECT Id FROM Account LIMIT 1];
        }
    }
    
    public static void triggerCalloutAfterDml() {
        // Intentionally trigger callout after DML exception for demonstration
        Account acc = new Account(Name = 'Test Account');
        insert acc;
        
        // This would cause a callout exception after DML
        Http http = new Http();
        HttpRequest request = new HttpRequest();
        request.setEndpoint('https://example.com/api');
        request.setMethod('GET');
        HttpResponse response = http.send(request);
    }
    
    public static void triggerStackOverflow() {
        // Reset counter at the start of a new invocation chain
        recursionCount = 0;
        triggerStackOverflowInternal();
    }
    
    private static void triggerStackOverflowInternal() {
        recursionCount++;
        
        // Guard against infinite recursion - stop before hitting platform limit
        if (recursionCount >= MAX_RECURSION_DEPTH) {
            throw new StackOverflowSimulatedException(
                'Stack overflow simulated: Maximum recursion depth of ' + MAX_RECURSION_DEPTH + ' reached'
            );
        }
        
        // Recursive call for demonstration
        triggerStackOverflowInternal();
    }
    
    public class StackOverflowSimulatedException extends Exception {}
}