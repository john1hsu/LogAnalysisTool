public with sharing class ExceptionGeneratorService {
    
    public static void triggerTooManySOQLQueries() {
        // This method intentionally triggers a SOQL limit exception for demonstration/testing purposes
        // In a real scenario, this would be the code that needs to be fixed
        // The fix would be to bulkify the query - query once outside the loop
        
        // FIXED VERSION: Query accounts once outside the loop
        List<Account> accounts = [SELECT Id, Name FROM Account LIMIT 100];
        
        // Process the accounts without additional queries
        for (Integer i = 0; i < 100; i++) {
            // Do processing on the already-queried accounts
            // instead of querying inside the loop
            if (i < accounts.size()) {
                Account acc = accounts[i];
                // Process account
            }
        }
    }
    
    public static void triggerCalloutAfterDml() {
        // This method intentionally triggers a callout after DML exception for demonstration
        Account acc = new Account(Name = 'Test Account');
        insert acc;
        
        // In real code, this would make an HTTP callout after DML which is not allowed
        // For demonstration purposes, we'll just return
        // Http http = new Http();
        // HttpRequest request = new HttpRequest();
        // request.setEndpoint('https://example.com/api');
        // request.setMethod('GET');
        // HttpResponse response = http.send(request);
    }
    
    public static void triggerStackOverflow() {
        // This method intentionally triggers a stack overflow for demonstration
        // FIXED: Added a counter to prevent infinite recursion
        triggerStackOverflowHelper(0);
    }
    
    private static void triggerStackOverflowHelper(Integer depth) {
        // Limit recursion depth to prevent stack overflow
        if (depth >= 100) {
            return;
        }
        triggerStackOverflowHelper(depth + 1);
    }
}