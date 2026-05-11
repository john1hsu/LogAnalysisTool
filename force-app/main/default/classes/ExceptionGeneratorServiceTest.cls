@IsTest
private class ExceptionGeneratorServiceTest {
    @IsTest
    static void triggerCpuLimitExceeded_returnsInTestContext() {
        Test.startTest();
        ExceptionGeneratorService.triggerCpuLimitExceeded();
        Test.stopTest();
    }

    @IsTest
    static void triggerTooManySOQLQueries_returnsInTestContext() {
        Test.startTest();
        ExceptionGeneratorService.triggerTooManySOQLQueries();
        Test.stopTest();
    }
}
