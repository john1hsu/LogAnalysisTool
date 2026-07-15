public with sharing class ExceptionGeneratorService {
    public static void triggerTooManySOQLQueries() {
        for (Integer i = 0; i < 101; i++) {
            List<Account> accounts = [SELECT Id FROM Account LIMIT 1];
        }
    }

    public static void triggerCalloutAfterDml() {
        // Perform the callout BEFORE any DML operation to avoid
        // "You have uncommitted work pending" exception.
        // Salesforce does not allow callouts after DML in the same transaction.
        Http http = new Http();
        HttpRequest request = new HttpRequest();
        request.setEndpoint('https://api.example.com/test');
        request.setMethod('GET');
        HttpResponse response = http.send(request);
        
        // DML operation moved AFTER the callout
        Account acc = new Account(Name = 'Test Account');
        insert acc;
    }

    public static void triggerStackOverflow() {
        triggerStackOverflow();
    }
}