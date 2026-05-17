public with sharing class ExceptionGeneratorService {
    
    public static void triggerTooManySOQLQueries() {
        // Intentionally trigger SOQL limit exception
        for (Integer i = 0; i < 101; i++) {
            List<Account> accounts = [SELECT Id, Name FROM Account LIMIT 1];
        }
    }
    
    public static void triggerCalloutAfterDml() {
        // Fix: Perform callout BEFORE DML to avoid "uncommitted work pending" exception
        // First, make the HTTP callout
        Http http = new Http();
        HttpRequest request = new HttpRequest();
        request.setEndpoint('https://api.example.com/test');
        request.setMethod('GET');
        HttpResponse response = http.send(request);
        
        // Then perform DML after the callout completes
        Account acc = new Account(Name = 'Test Account for Callout Demo');
        insert acc;
    }
    
    public static void triggerStackOverflow() {
        // Intentionally trigger stack overflow via infinite recursion
        triggerStackOverflow();
    }
}