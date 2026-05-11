@IsTest
private class ExceptionGeneratorServiceTest {
    @IsTest
    static void triggerTooManySOQLQueries_returnsInTestContext() {
        Test.startTest();
        ExceptionGeneratorService.triggerTooManySOQLQueries();
        Test.stopTest();
    }
}
