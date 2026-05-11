@IsTest
private class ExceptionGeneratorServiceTest {
    @IsTest
    static void triggerTooManySOQLQueries_returnsInTestContext() {
        Test.startTest();
        ExceptionGeneratorService.triggerTooManySOQLQueries();
        Test.stopTest();
    }

    @IsTest
    static void triggerCalloutAfterDml_returnsInTestContext() {
        Test.startTest();
        ExceptionGeneratorService.triggerCalloutAfterDml();
        Test.stopTest();
    }

    @IsTest
    static void triggerStackOverflow_returnsInTestContext() {
        Test.startTest();
        ExceptionGeneratorService.triggerStackOverflow();
        Test.stopTest();
    }
}
