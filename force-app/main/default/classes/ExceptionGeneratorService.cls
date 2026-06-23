public with sharing class ExceptionGeneratorService {
    
    public static void triggerTooManySOQLQueries() {
        // Intentionally trigger SOQL limit exception for testing
        for (Integer i = 0; i < 101; i++) {
            List<Account> accounts = [SELECT Id FROM Account LIMIT 1];
        }
    }
    
    public static void triggerCalloutAfterDml() {
        // Make the HTTP callout BEFORE any DML operations
        // to avoid "uncommitted work pending" error
        Http http = new Http();
        HttpRequest request = new HttpRequest();
        request.setEndpoint('https://api.example.com/test');
        request.setMethod('GET');
        HttpResponse response = http.send(request);
        
        // Now perform DML after the callout completes
        Account acc = new Account(Name = 'Test Account');
        insert acc;
    }
    
    public static void triggerStackOverflow() {
        // Intentionally trigger stack overflow for testing
        triggerStackOverflow();
    }
}