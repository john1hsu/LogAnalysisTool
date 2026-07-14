public with sharing class ExceptionGeneratorService {
    public static void triggerTooManySOQLQueries() {
        // Intentionally trigger SOQL limit exception
        for (Integer i = 0; i < 101; i++) {
            List<Account> accts = [SELECT Id FROM Account LIMIT 1];
        }
    }

    public static void triggerCalloutAfterDml() {
        // Perform callout BEFORE DML to avoid "uncommitted work pending" exception
        Http http = new Http();
        HttpRequest request = new HttpRequest();
        request.setEndpoint('https://api.example.com/test');
        request.setMethod('GET');
        HttpResponse response = http.send(request);
        
        // Now perform DML after callout completes
        Account acct = new Account(Name = 'Test Account');
        insert acct;
    }

    public static void triggerStackOverflow() {
        // Intentionally trigger stack overflow via recursion
        triggerStackOverflow();
    }
}
