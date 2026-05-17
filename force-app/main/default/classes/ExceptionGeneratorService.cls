public with sharing class ExceptionGeneratorService {
    
    public static void triggerTooManySOQLQueries() {
        // Intentionally trigger SOQL limit exception for testing/demo purposes
        for (Integer i = 0; i < 101; i++) {
            List<Account> accounts = [SELECT Id, Name FROM Account LIMIT 1];
        }
    }
    
    public static void triggerCalloutAfterDml() {
        // Perform DML operation
        Account acc = new Account(Name = 'Test Account for Callout Demo');
        insert acc;
        
        // Use @future method to make callout asynchronously after DML
        // This avoids the "uncommitted work pending" error
        makeCalloutAsync();
    }
    
    @future(callout=true)
    private static void makeCalloutAsync() {
        // Make HTTP callout in async context where DML has been committed
        Http http = new Http();
        HttpRequest request = new HttpRequest();
        request.setEndpoint('https://api.example.com/test');
        request.setMethod('GET');
        request.setTimeout(10000);
        
        try {
            HttpResponse response = http.send(request);
        } catch (Exception e) {
            // Log or handle callout errors as needed
            System.debug('Callout error: ' + e.getMessage());
        }
    }
    
    public static void triggerStackOverflow() {
        // Intentionally trigger stack overflow for testing/demo purposes
        triggerStackOverflow();
    }
}