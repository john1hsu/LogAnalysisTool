import { LightningElement, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import triggerTooManySOQLQueries from '@salesforce/apex/ExceptionGeneratorController.triggerTooManySOQLQueries';
import triggerCalloutAfterDml from '@salesforce/apex/ExceptionGeneratorController.triggerCalloutAfterDml';
import triggerStackOverflow from '@salesforce/apex/ExceptionGeneratorController.triggerStackOverflow';
import getRecentLogs from '@salesforce/apex/ExceptionGeneratorController.getRecentLogs';
import getLogById from '@salesforce/apex/ExceptionGeneratorController.getLogById';
import enableTraceFlag from '@salesforce/apex/ExceptionGeneratorController.enableTraceFlag';

const OLLAMA_ENDPOINT = 'http://localhost:11435/api/generate';
const OLLAMA_MODEL = 'llama3.2:3b';

export default class ApexLogAnalyzer extends LightningElement {
    @track analysisResult;
    @track isAnalyzing = false;
    @track isLoadingLogs = false;
    @track recentLogs;

    get ollamaModel() {
        return OLLAMA_MODEL;
    }

    handleEnableTrace() {
        enableTraceFlag()
            .then(() => {
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Trace Enabled',
                        message: 'Debug trace flag set for 30 minutes. You can now trigger errors and retrieve logs.',
                        variant: 'success'
                    })
                );
            })
            .catch((error) => {
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Enable Trace Failed',
                        message: error.body ? error.body.message : error.message,
                        variant: 'error'
                    })
                );
            });
    }

    handleTriggerSOQL() {
        triggerTooManySOQLQueries()
            .catch((error) => {
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Apex Error',
                        message: error.body.message,
                        variant: 'error'
                    })
                );
            });
    }

    handleTriggerCalloutAfterDml() {
        triggerCalloutAfterDml()
            .catch((error) => {
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Apex Error',
                        message: error.body.message,
                        variant: 'error'
                    })
                );
            });
    }

    handleTriggerStackOverflow() {
        triggerStackOverflow()
            .catch((error) => {
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Apex Error',
                        message: error.body.message,
                        variant: 'error'
                    })
                );
            });
    }

    handleLoadLogs() {
        this.isLoadingLogs = true;
        this.recentLogs = null;
        this.analysisResult = null;

        getRecentLogs()
            .then((logs) => {
                this.recentLogs = logs.map((log) => ({
                    ...log,
                    formattedDate: new Date(log.logDate).toLocaleString(),
                    sizeKb: Math.round(log.logLength / 1024)
                }));
            })
            .catch((error) => {
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Load Logs Failed',
                        message: error.body ? error.body.message : error.message,
                        variant: 'error'
                    })
                );
            })
            .finally(() => {
                this.isLoadingLogs = false;
            });
    }

    // ~12 000 chars ≈ 3 000 tokens, leaving headroom for system prompt + response in a 4 096-token context window
    static MAX_FULL_LOG_CHARS = 12000;

    extractErrorLines(logBody) {
        const ERROR_EVENTS = [
            'EXCEPTION_THROWN',
            'FATAL_ERROR',
            'LIMIT_USAGE_FOR_NS',
            'SOQL_EXECUTE_BEGIN.*Too many',
            'System\\.LimitException',
            'System\\.CalloutException',
            'System\\.DmlException',
            'System\\.NullPointerException',
            'System\\.QueryException',
            'Caused by',
            'EXECUTION_FINISHED.*EXCEPTION',
            'CODE_UNIT_FINISHED.*EXCEPTION'
        ];
        const ERROR_PATTERN = new RegExp(ERROR_EVENTS.join('|'));
        return logBody
            .split('\n')
            .filter((line) => ERROR_PATTERN.test(line))
            .join('\n');
    }

    handleAnalyzeLog(event) {
        const logId = event.target.dataset.logId;
        this.isAnalyzing = true;
        this.analysisResult = null;

        getLogById({ logId })
            .then((result) => {
                const logBody = result.logBody;
                const isTruncated = logBody.length > ApexLogAnalyzer.MAX_FULL_LOG_CHARS;
                let logContent;
                let preamble;

                if (!isTruncated) {
                    logContent = logBody;
                    preamble = 'FULL DEBUG LOG:';
                } else {
                    const errorLines = this.extractErrorLines(logBody);
                    if (!errorLines) {
                        this.analysisResult = 'No errors or exceptions detected in this log. The operation completed successfully.';
                        this.isAnalyzing = false;
                        return Promise.resolve(null);
                    }
                    logContent = errorLines;
                    preamble = 'KEY LOG LINES (log was too large to send in full — error lines extracted):';
                }

                const system = 'You are a Salesforce Apex log analyzer. For each error or exception found, respond in this exact format:\n\nFINDING: <one-line description>\nEVIDENCE: <quote the exact line(s) from the log that prove this>\nEXPLANATION: <root cause and how to fix it>\n\nAlways copy the exact line text into EVIDENCE. Do not paraphrase it. If there are no errors, say so explicitly.';

                const prompt = preamble + '\n' + logContent + '\n\nAnalyze this log and report any errors or exceptions using the format above.';

                return fetch(OLLAMA_ENDPOINT, {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json' },
                    body: JSON.stringify({
                        model: OLLAMA_MODEL,
                        system: system,
                        prompt: prompt,
                        stream: false
                    })
                }).catch((fetchError) => {
                    throw new Error(
                        `Network error connecting to Ollama at ${OLLAMA_ENDPOINT}: ${fetchError.message}. ` +
                        `Ensure Ollama is running with CORS enabled: OLLAMA_ORIGINS="${window.location.origin}" ollama serve`
                    );
                });
            })
            .then((response) => {
                if (response === null) return null;
                if (!response.ok) {
                    return response.text().then((body) => {
                        throw new Error(`Ollama returned HTTP ${response.status}: ${body}`);
                    });
                }
                return response.json();
            })
            .then((data) => {
                if (data !== null) {
                    this.analysisResult = data.response;
                }
            })
            .catch((error) => {
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Analysis Failed',
                        message: error.body ? error.body.message : error.message,
                        variant: 'error'
                    })
                );
            })
            .finally(() => {
                this.isAnalyzing = false;
            });
    }

    handleDownloadLog(event) {
        const logId = event.target.dataset.logId;

        getLogById({ logId })
            .then((result) => {
                const markdown = [
                    '# Apex Log',
                    '',
                    `**Log ID:** ${result.logId}`,
                    `**User:** ${result.logUser}`,
                    `**Timestamp:** ${result.logDate}`,
                    '',
                    '```',
                    result.logBody,
                    '```'
                ].join('\n');

                const blob = new Blob([markdown], { type: 'text/markdown' });
                const url = URL.createObjectURL(blob);
                const a = document.createElement('a');
                a.href = url;
                a.download = 'apex-log.md';
                document.body.appendChild(a);
                a.click();
                document.body.removeChild(a);
                URL.revokeObjectURL(url);
            })
            .catch((error) => {
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Download Failed',
                        message: error.body ? error.body.message : error.message,
                        variant: 'error'
                    })
                );
            });
    }
}
