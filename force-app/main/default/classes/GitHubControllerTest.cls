@IsTest
private class GitHubControllerTest {
    @IsTest
    static void dispatchFixWorkflow_noSettings_throwsAuraHandledException() {
        Test.startTest();
        try {
            GitHubController.dispatchFixWorkflow('ExceptionGeneratorService', 'Too many SOQL queries');
            Assert.fail('Expected AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e.getMessage());
        }
        Test.stopTest();
    }
}
