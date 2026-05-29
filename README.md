# Log Analysis Tool

A Salesforce DX application for triggering, capturing, and AI-analyzing Apex exceptions using Amazon Bedrock (Anthropic Claude). All AI calls run server-side in Apex via an AWS Signature V4 Named Credential — no local services or browser workarounds are required.

## Prerequisites

- [Salesforce CLI](https://developer.salesforce.com/docs/atlas.en-us.sfdx_setup.meta/sfdx_setup/sfdx_setup_intro.htm)
- [Node.js](https://nodejs.org/) (v18+) — for development tooling only
- An AWS account with Amazon Bedrock access and the Anthropic Claude model enabled

## Amazon Bedrock Setup

AI analysis is performed by calling Amazon Bedrock from Apex through the `Bedrock_API` Named Credential, which is authenticated with AWS Signature V4. After deploying the metadata, configure the credential once in Setup.

### 1. Enable Bedrock model access

This tool uses **Anthropic Claude Sonnet 4.6**, which on Bedrock is invoked through a US cross-Region inference profile (`us.anthropic.claude-sonnet-4-6`) rather than a base model ID. Serverless models are auto-enabled per AWS account, so access is governed by IAM — ensure the IAM user/role has `bedrock:InvokeModel` on both the inference profile and the underlying foundation model in the destination regions (`us-east-1`, `us-east-2`, `us-west-2`). For Anthropic models, also submit the one-time first-time-use form via the Bedrock console playground before the first call.

### 2. Configure the External Credential

1. Go to **Setup → Named Credentials → External Credentials** and open **Bedrock API**.
2. Under the `BedrockPrincipal` principal, add the AWS authentication parameters:
   - **AWS Access Key ID**
   - **AWS Secret Access Key**
   - Region: `us-east-1`
   - Service: `bedrock`
3. The `Bedrock API` Named Credential is preconfigured with endpoint `https://bedrock-runtime.us-east-1.amazonaws.com` and will sign requests automatically.

### 3. Assign permission sets

Assign both permission sets to users of the tool:

- **Log Analysis Tool User** — app/tab visibility plus Apex access to `BedrockController`/`BedrockService`.
- **Log Analysis Tool API Access** — grants the `Bedrock_API-BedrockPrincipal` external credential principal access (and the Tooling API principal).

## Using the Log Analysis Tool

Open the org and navigate to the **Log Analysis Tool Setup** app page.

The component provides the following buttons in order:

| Button | Description |
|---|---|
| **Enable Trace** | Sets a `USER_DEBUG` trace flag on your user for 30 minutes via the Tooling API. Click this before triggering exceptions. |
| **Trigger CPU Limit Error** | Runs an infinite loop to produce a `System.LimitException: Apex CPU time limit exceeded` log. |
| **Trigger Too Many SOQL Queries** | Executes 101 SOQL queries to produce a `System.LimitException: Too many SOQL queries` log. |
| **Download Log** | Fetches the most recent Apex log and downloads it as a Markdown file. |
| **Analyze Log** | Fetches the most recent Apex log and sends it to Amazon Bedrock (Claude) for AI analysis. |

### Typical workflow

1. Click **Enable Trace** — wait for the success toast confirming the 30-minute window.
2. Click a trigger button (**CPU Limit Error** or **Too Many SOQL Queries**).
3. Click **Analyze Log** (or **Download Log**) to retrieve and inspect the resulting log.

## Project Structure

```
force-app/main/default/
├── classes/
│   ├── ExceptionGeneratorController.cls   # @AuraEnabled entry points
│   ├── ExceptionGeneratorService.cls      # Exception trigger logic
│   ├── ApexLogService.cls                 # Tooling API log retrieval
│   ├── TraceFlagService.cls               # Tooling API trace flag management
│   ├── BedrockController.cls              # @AuraEnabled Bedrock entry point
│   └── BedrockService.cls                 # Amazon Bedrock (Claude) callout
├── lwc/
│   └── cpuLimitTrigger/                   # Main UI component
├── namedCredentials/
│   ├── LogAnalysisToolAPI.namedCredential-meta.xml
│   └── Bedrock_API.namedCredential-meta.xml
└── externalCredentials/
    ├── LogAnalysisToolAPI.externalCredential-meta.xml
    └── Bedrock_API.externalCredential-meta.xml
```

## Named Credential Setup

The `LogAnalysisToolAPI` Named Credential must be authenticated before log retrieval works. After deploying:

1. Go to **Setup → Named Credentials** and open `Log Analysis Tool API`.
2. Set the endpoint to your org's My Domain URL (e.g. `https://boozallenhamiltion-dev-ed.develop.my.salesforce.com`).
3. Go to **Setup → External Credentials** → `Log Analysis Tool API` → **Authenticate** under the `LogAnalysisToolAPIUser` principal.
4. Assign the `LogAnalysisToolAPIAccess` permission set to your user.

## Salesforce DX Resources

- [Salesforce Extensions Documentation](https://developer.salesforce.com/tools/vscode/)
- [Salesforce DX Developer Guide](https://developer.salesforce.com/docs/atlas.en-us.sfdx_dev.meta/sfdx_dev/sfdx_dev_intro.htm)
- [Salesforce CLI Command Reference](https://developer.salesforce.com/docs/atlas.en-us.sfdx_cli_reference.meta/sfdx_cli_reference/cli_reference.htm)
