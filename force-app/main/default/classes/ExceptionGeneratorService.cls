public with sharing class ExceptionGeneratorService {
    private static final Integer MAX_RECURSION_DEPTH = 1000;
    
    public static void triggerTooManySOQLQueries() {
        for (Integer i = 0; i < 101; i++) {
            List<Account> accounts = [SELECT Id FROM Account LIMIT 1];
        }
    }

    public static void triggerCalloutAfterDml() {
        Account acc = new Account(Name = 'Test DML Account');
        insert acc;
        
        Http http = new Http();
        HttpRequest request = new HttpRequest();
        request.setEndpoint('https://example.com/api');
        request.setMethod('GET');
        HttpResponse response = http.send(request);
    }

    public static void triggerStackOverflow() {
        triggerStackOverflowHelper(0);
    }
    
    private static void triggerStackOverflowHelper(Integer depth) {
        if (depth >= MAX_RECURSION_DEPTH) {
            throw new ExceptionGeneratorException('Stack overflow simulation: max depth ' + MAX_RECURSION_DEPTH + ' reached');
        }
        triggerStackOverflowHelper(depth + 1);
    }
    
    public class ExceptionGeneratorException extends Exception {}
}