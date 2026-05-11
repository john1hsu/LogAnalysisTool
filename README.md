# Log Analysis Tool

A Salesforce DX application for triggering, capturing, and AI-analyzing Apex exceptions using a local Ollama instance.

## Prerequisites

- [Salesforce CLI](https://developer.salesforce.com/docs/atlas.en-us.sfdx_setup.meta/sfdx_setup/sfdx_setup_intro.htm)
- [Node.js](https://nodejs.org/) (v18+)
- [Ollama](https://ollama.com/) installed locally
- Google Chrome (required — Safari blocks HTTP localhost calls from HTTPS pages)

## Local Services Setup

Two local services must be running whenever you use the Log Analysis Tool in the org.

### 1. Ollama

Ollama must be started from a terminal (not the menubar app) so the `OLLAMA_ORIGINS` environment variable is respected.

```bash
OLLAMA_ORIGINS="https://boozallenhamiltion-dev-ed.develop.my.salesforce.com,https://boozallenhamiltion-dev-ed.develop.lightning.force.com" ollama serve
```

On first use, pull the model:

```bash
ollama pull llama3.2:3b
```

Verify Ollama is running:

```bash
curl -s http://localhost:11434/api/tags
```

### 2. Ollama CORS Proxy

Chrome blocks direct `https → http://localhost` requests due to the Private Network Access policy. The included proxy adds the required `Access-Control-Allow-Private-Network: true` header and forwards traffic to Ollama.

The proxy listens on port `11435` and forwards to Ollama on port `11434`.

```bash
npm run ollama:proxy
```

Verify the proxy is working:

```bash
curl -s http://localhost:11435/api/generate \
  -X POST -H 'Content-Type: application/json' \
  -d '{"model":"llama3.2:3b","prompt":"hello","stream":false}' | head -c 100
```

## Using the Log Analysis Tool

Once both local services are running, open the org in Chrome and navigate to the **Log Analysis Tool Setup** app page.

The component provides the following buttons in order:

| Button | Description |
|---|---|
| **Enable Trace** | Sets a `USER_DEBUG` trace flag on your user for 30 minutes via the Tooling API. Click this before triggering exceptions. |
| **Trigger CPU Limit Error** | Runs an infinite loop to produce a `System.LimitException: Apex CPU time limit exceeded` log. |
| **Trigger Too Many SOQL Queries** | Executes 101 SOQL queries to produce a `System.LimitException: Too many SOQL queries` log. |
| **Download Log** | Fetches the most recent Apex log and downloads it as a Markdown file. |
| **Analyze Log** | Fetches the most recent Apex log and sends it to the local Ollama instance for AI analysis. |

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
│   └── TraceFlagService.cls               # Tooling API trace flag management
├── lwc/
│   └── cpuLimitTrigger/                   # Main UI component
├── namedCredentials/
│   └── LogAnalysisToolAPI.namedCredential-meta.xml
└── externalCredentials/
    └── LogAnalysisToolAPI.externalCredential-meta.xml
scripts/
└── ollama-proxy.js                        # Local CORS proxy for Ollama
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
