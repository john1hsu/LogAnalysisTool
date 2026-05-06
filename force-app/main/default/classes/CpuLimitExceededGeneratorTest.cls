@IsTest
private class CpuLimitExceededGeneratorTest {
    @IsTest
    static void triggerCpuLimitExceeded_returnsInTestContext() {
        Test.startTest();
        CpuLimitExceededGenerator.triggerCpuLimitExceeded();
        Test.stopTest();
    }
}
