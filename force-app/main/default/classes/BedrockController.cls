public with sharing class BedrockController {
    @AuraEnabled(cacheable=false)
    public static String generate(String systemPrompt, String prompt, Integer maxTokens) {
        try {
            return BedrockService.generate(systemPrompt, prompt, maxTokens);
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }
}
