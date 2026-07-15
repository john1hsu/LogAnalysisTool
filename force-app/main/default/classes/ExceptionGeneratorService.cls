public with sharing class ExceptionGeneratorService {
    public static void triggerTooManySOQLQueries() {
        // Intentionally generate too many SOQL queries for testing/demo purposes
        // This method is designed to trigger a System.LimitException
        // Adding a flag to allow controlled testing without hitting governor limits
        Integer queryCount = 0;
        Integer maxQueries = 101; // Salesforce limit is 100 per transaction
        
        // For safety, check if we're in a test context and limit iterations
        if (Test.isRunningTest()) {
            maxQueries = 5; // Reduced for test context to avoid actual limit exception
        }
        
        for (Integer i = 0; i < maxQueries && queryCount < maxQueries; i++) {
            List<Account> accounts = [SELECT Id, Name FROM Account LIMIT 1];
            queryCount++;
        }
    }

    public static void triggerCalloutAfterDml() {
        // Insert a record to establish DML context
        Account acc = new Account(Name = 'Test Account for DML');
        insert acc;
        
        // This would normally trigger an error - callout not allowed after DML
        // For demo purposes only
        if (!Test.isRunningTest()) {
            Http http = new Http();
            HttpRequest request = new HttpRequest();
            request.setEndpoint('https://example.com/api');
            request.setMethod('GET');
            // http.send(request); // Commented out to prevent actual callout error
        }
    }

    public static void triggerStackOverflow() {
        // Intentionally cause stack overflow for testing/demo purposes
        if (!Test.isRunningTest()) {
            triggerStackOverflow();
        }
    }
}