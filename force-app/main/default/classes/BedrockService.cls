public with sharing class BedrockService {
    private static final String NAMED_CRED = 'callout:Bedrock_API';
    // Claude Sonnet 4.6 is only available via a cross-Region inference profile,
    // not a base model ID. 'global.' routes across all supported commercial
    // regions for the widest on-demand capacity (mitigates 503 errors).
    private static final String MODEL_ID = 'global.anthropic.claude-sonnet-4-6';
    private static final String ANTHROPIC_VERSION = 'bedrock-2023-05-31';
    private static final Integer DEFAULT_MAX_TOKENS = 1024;

    public class BedrockException extends Exception {}

    public static String generate(String systemPrompt, String prompt, Integer maxTokens) {
        if (String.isBlank(prompt)) {
            throw new BedrockException('Prompt is required.');
        }
        Integer tokens = (maxTokens != null && maxTokens > 0) ? maxTokens : DEFAULT_MAX_TOKENS;

        List<Object> messages = new List<Object>{
            new Map<String, Object>{ 'role' => 'user', 'content' => prompt }
        };
        Map<String, Object> body = new Map<String, Object>{
            'anthropic_version' => ANTHROPIC_VERSION,
            'max_tokens' => tokens,
            'messages' => messages
        };
        if (String.isNotBlank(systemPrompt)) {
            body.put('system', systemPrompt);
        }

        HttpRequest req = new HttpRequest();
        req.setEndpoint(NAMED_CRED + '/model/' + MODEL_ID + '/invoke');
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setHeader('Accept', 'application/json');
        req.setBody(JSON.serialize(body));
        req.setTimeout(120000);

        HttpResponse res;
        try {
            res = new Http().send(req);
        } catch (CalloutException e) {
            throw new BedrockException('Bedrock callout failed: ' + e.getMessage());
        }

        if (res.getStatusCode() != 200) {
            throw new BedrockException(
                'Bedrock returned HTTP ' + res.getStatusCode() + ': ' + res.getBody()
            );
        }

        return extractText(res.getBody());
    }

    // Bedrock's Claude Messages API returns {"content":[{"type":"text","text":"..."}], ...}.
    private static String extractText(String responseBody) {
        Map<String, Object> parsed = (Map<String, Object>) JSON.deserializeUntyped(responseBody);
        Object contentObj = parsed.get('content');
        if (!(contentObj instanceof List<Object>)) {
            throw new BedrockException('Unexpected Bedrock response shape: ' + responseBody);
        }
        List<Object> content = (List<Object>) contentObj;
        String text = '';
        for (Object block : content) {
            Map<String, Object> blockMap = (Map<String, Object>) block;
            if (blockMap.get('text') != null) {
                text += String.valueOf(blockMap.get('text'));
            }
        }
        return text;
    }
}
