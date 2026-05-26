import { LightningElement, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import triggerTooManySOQLQueries from '@salesforce/apex/ExceptionGeneratorController.triggerTooManySOQLQueries';
import triggerCalloutAfterDml from '@salesforce/apex/ExceptionGeneratorController.triggerCalloutAfterDml';
import triggerStackOverflow from '@salesforce/apex/ExceptionGeneratorController.triggerStackOverflow';
import getRecentLogs from '@salesforce/apex/ExceptionGeneratorController.getRecentLogs';
import getLogById from '@salesforce/apex/ExceptionGeneratorController.getLogById';
import getLogSnippet from '@salesforce/apex/ExceptionGeneratorController.getLogSnippet';
import enableTraceFlag from '@salesforce/apex/ExceptionGeneratorController.enableTraceFlag';

const OLLAMA_ENDPOINT = 'http://localhost:11435/api/generate';
const OLLAMA_MODEL = 'llama3.2:3b';

export default class ApexLogAnalyzer extends LightningElement {
    @track isLoadingLogs = false;
    @track recentLogs;
    @track viewedLog = null;
    @track isLoadingView = false;
    @track isNamingLogs = false;
    @track analyzedLogId = null;
    @track analyzedLogMeta = null;

    get hasViewedLog() {
        return !!this.viewedLog;
    }

    get hasAnalyzedLog() {
        return !!this.analyzedLogId;
    }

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
        this.isNamingLogs = false;
        this.recentLogs = null;
        this.analysisResult = null;
        this.findingResult = null;
        this.logClassNames = [];
        this.prLink = null;

        getRecentLogs()
            .then((logs) => {
                const mapped = logs.map((log) => ({
                    ...log,
                    formattedDate: new Date(log.logDate).toLocaleString(),
                    sizeKb: Math.round(log.logLength / 1024),
                    displayName: log.operation
                }));
                this.isLoadingLogs = false;
                this.isNamingLogs = true;
                // Wait for all naming requests to settle before showing the card.
                return Promise.allSettled(
                    mapped.map((log) =>
                        this.nameLogWithOllama(log.logId, log.operation).then((name) => ({ ...log, displayName: name || log.operation }))
                    )
                ).then((results) => {
                    this.recentLogs = results.map((r) => (r.status === 'fulfilled' ? r.value : r.reason));
                });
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
                this.isNamingLogs = false;
            });
    }

    buildLogSummary(snippet, operation) {
        const lines = snippet.split('\n');
        let hasFatalError = false;
        let fatalMessage = '';
        const codeUnits = [];

        for (const line of lines) {
            if (line.includes('FATAL_ERROR')) {
                hasFatalError = true;
                // Extract the error message after the last pipe
                const parts = line.split('|');
                fatalMessage = parts[parts.length - 1].trim();
            }
            if ((line.includes('CODE_UNIT_STARTED') || line.includes('METHOD_ENTRY')) && codeUnits.length < 4) {
                const parts = line.split('|');
                const last = parts[parts.length - 1].trim();
                // Only capture user-defined class entries (not system internals)
                if (/^[A-Z][a-zA-Z0-9_]+\./.test(last) && !codeUnits.includes(last)) {
                    codeUnits.push(last);
                }
            }
        }

        const lines2 = [
            'Operation: ' + operation,
            'Fatal error: ' + (hasFatalError ? fatalMessage || 'yes' : 'none'),
            'Code units: ' + (codeUnits.length ? codeUnits.join(', ') : 'unknown')
        ];
        return lines2.join('\n');
    }

    /**
     * Fetches the first ~1000 bytes of a log, extracts key signals, and asks
     * Ollama to produce a short title based on structured facts — not raw bytes.
     * Returns a Promise resolving to the title string or null on failure.
     */
    nameLogWithOllama(logId, operation) {
        return getLogSnippet({ logId })
            .then((snippet) => {
                const summary = this.buildLogSummary(snippet, operation || '');
                const system =
                    'You are a log titler. Given structured facts about a Salesforce Apex debug log execution, ' +
                    'respond with ONLY a Title Case title of 3-6 words describing what happened. ' +
                    'If "Fatal error" is "none", this is a successful execution — do NOT invent an error in the title. ' +
                    'Base the title on the Operation and Code units fields. ' +
                    'No verbs, no punctuation, no articles unless needed. Maximum 50 characters. ' +
                    'Success examples: "Recent Log Retrieval", "Contact Trigger Execution", "Batch Job Complete". ' +
                    'Error examples: "Too Many SOQL Queries", "Stack Overflow Error", "Callout After DML".';
                const prompt = 'Log facts:\n' + summary;
                return fetch(OLLAMA_ENDPOINT, {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json' },
                    body: JSON.stringify({ model: OLLAMA_MODEL, system, prompt, stream: false, options: { num_thread: 10 } })
                });
            })
            .then((response) => {
                if (!response || !response.ok) return null;
                return response.json();
            })
            .then((data) => {
                if (!data?.response) return null;
                let name = data.response.trim().replace(/[.!?,;]+$/, '');
                if (name.length > 50) {
                    name = name.slice(0, 50).replace(/\s+\S*$/, '');
                }
                return name || null;
            })
            .catch(() => null);
    }

    handleAnalyzeLog(event) {
        const logId = event.target.dataset.logId;
        const meta = this.recentLogs?.find((l) => l.logId === logId);
        this.analyzedLogId = logId;
        this.analyzedLogMeta = {
            operation: meta ? meta.displayName : logId,
            formattedDate: meta ? meta.formattedDate : ''
        };
    }

    handleCloseAnalysis() {
        this.analyzedLogId = null;
        this.analyzedLogMeta = null;
    }

    handleViewLog(event) {
        const logId = event.target.dataset.logId;
        const meta = this.recentLogs.find((l) => l.logId === logId);
        this.isLoadingView = true;
        this.viewedLog = null;

        getLogById({ logId })
            .then((result) => {
                this.viewedLog = {
                    operation: meta ? meta.operation : logId,
                    formattedDate: meta ? meta.formattedDate : '',
                    logBody: result.logBody
                };
            })
            .catch((error) => {
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Load Failed',
                        message: error.body ? error.body.message : error.message,
                        variant: 'error'
                    })
                );
            })
            .finally(() => {
                this.isLoadingView = false;
            });
    }

    handleCloseLog() {
        this.viewedLog = null;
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
