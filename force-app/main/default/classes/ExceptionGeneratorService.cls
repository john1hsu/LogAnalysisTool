public with sharing class ExceptionGeneratorService {
    
    /**
     * Simulates a "Too many SOQL queries" scenario for demonstration/testing purposes.
     * Instead of actually hitting the governor limit (which causes unrecoverable errors),
     * this method performs a controlled number of queries and throws a simulated exception.
     */
    public static void triggerTooManySOQLQueries() {
        // Perform a small number of queries to demonstrate the pattern
        // without actually hitting governor limits
        Integer queryCount = 0;
        final Integer MAX_DEMO_QUERIES = 5;
        
        for (Integer i = 0; i < MAX_DEMO_QUERIES; i++) {
            List<Account> accounts = [SELECT Id, Name FROM Account LIMIT 1];
            queryCount++;
        }
        
        // Throw a simulated exception to demonstrate error handling
        // without actually causing an unrecoverable LimitException
        throw new SimulatedLimitException(
            'Simulated: Too many SOQL queries: 101. ' +
            'Actual queries executed: ' + queryCount + '. ' +
            'This is a demonstration of what happens when SOQL limits are exceeded.'
        );
    }

    public static void triggerCalloutAfterDml() {
        // Simulate DML followed by callout scenario
        // In real scenario, this would cause CalloutException
        Account testAccount = new Account(Name = 'Test Account for Callout Demo');
        insert testAccount;
        
        // Clean up the test record
        delete testAccount;
        
        // Throw simulated exception instead of actually attempting callout after DML
        throw new SimulatedLimitException(
            'Simulated: You have uncommitted work pending. Please commit or rollback before calling out.'
        );
    }

    public static void triggerStackOverflow() {
        // Instead of actual recursion that crashes, demonstrate the concept
        Integer recursionDepth = 0;
        final Integer MAX_DEMO_DEPTH = 10;
        
        // Simulate tracking recursion depth
        for (Integer i = 0; i < MAX_DEMO_DEPTH; i++) {
            recursionDepth++;
        }
        
        throw new SimulatedLimitException(
            'Simulated: Maximum stack depth reached. ' +
            'Recursion depth: ' + recursionDepth + '. ' +
            'This demonstrates what happens with uncontrolled recursion.'
        );
    }
    
    /**
     * Custom exception class for simulating governor limit exceptions
     * in a controlled, recoverable manner.
     */
    public class SimulatedLimitException extends Exception {}
}