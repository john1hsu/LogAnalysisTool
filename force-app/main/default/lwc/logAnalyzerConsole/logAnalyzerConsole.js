import { LightningElement, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getLogsPage from '@salesforce/apex/ExceptionGeneratorController.getLogsPage';
import getLogById from '@salesforce/apex/ExceptionGeneratorController.getLogById';
import getLogSnippet from '@salesforce/apex/ExceptionGeneratorController.getLogSnippet';
import enableTraceFlag from '@salesforce/apex/ExceptionGeneratorController.enableTraceFlag';

const OLLAMA_ENDPOINT = 'http://localhost:11435/api/generate';
const OLLAMA_MODEL = 'llama3.2:3b';
const PAGE_SIZE = 10;

const BADGE_ERROR = 'background:#c23934;color:white;border-radius:4px;padding:1px 8px;font-size:0.7rem;font-weight:700';
const BADGE_CLEAN = 'background:#04844b;color:white;border-radius:4px;padding:1px 8px;font-size:0.7rem;font-weight:700';

export default class LogAnalyzerConsole extends LightningElement {
    @track recentLogs = [];
    @track isLoadingLogs = false;
    @track isNamingLogs = false;
    @track isLoadingMore = false;
    @track hasMore = true;
    currentOffset = 0;

    @track viewedLog = null;
    @track isLoadingView = false;

    @track analyzedLogId = null;
    @track analyzedLogMeta = null;

    get ollamaModel() { return OLLAMA_MODEL; }
    get hasViewedLog() { return !!this.viewedLog; }
    get hasAnalyzedLog() { return !!this.analyzedLogId; }
    get hasLogs() { return this.recentLogs && this.recentLogs.length > 0; }

    connectedCallback() {
        this.loadPage();
    }

    // ─── Trace flag ──────────────────────────────────────────────────────────

    handleEnableTrace() {
        enableTraceFlag()
            .then(() => {
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Trace Enabled',
                    message: 'Debug trace flag set for 30 minutes.',
                    variant: 'success'
                }));
            })
            .catch((error) => {
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Enable Trace Failed',
                    message: error.body ? error.body.message : error.message,
                    variant: 'error'
                }));
            });
    }

    // ─── Log loading ─────────────────────────────────────────────────────────

    handleLoadMore() {
        this.loadPage();
    }

    loadPage() {
        const isFirst = this.currentOffset === 0;
        if (isFirst) {
            this.isLoadingLogs = true;
        } else {
            this.isLoadingMore = true;
        }

        getLogsPage({ pageSize: PAGE_SIZE, offset: this.currentOffset })
            .then((logs) => {
                const mapped = logs.map((log) => ({
                    ...log,
                    formattedDate: new Date(log.logDate).toLocaleString(),
                    sizeKb: Math.round(log.logLength / 1024),
                    displayName: log.operation,
                    statusLabel: '',
                    statusStyle: ''
                }));

                this.hasMore = logs.length === PAGE_SIZE;
                this.currentOffset += logs.length;

                if (isFirst) {
                    this.isLoadingLogs = false;
                    this.isNamingLogs = true;
                    // Wait for all naming to settle before rendering the first batch.
                    return Promise.allSettled(
                        mapped.map((log) =>
                            this.nameAndClassifyLog(log.logId, log.operation)
                                .then((info) => this.applyLogInfo(log, info))
                        )
                    ).then((results) => {
                        this.recentLogs = results.map((r) => (r.status === 'fulfilled' ? r.value : r.reason));
                    });
                }

                // Load More: append placeholders immediately, name in the background.
                this.isLoadingMore = false;
                const startIdx = this.recentLogs.length;
                this.recentLogs = [...this.recentLogs, ...mapped];
                mapped.forEach((log, i) => {
                    this.nameAndClassifyLog(log.logId, log.operation).then((info) => {
                        const updated = [...this.recentLogs];
                        updated[startIdx + i] = this.applyLogInfo(updated[startIdx + i], info);
                        this.recentLogs = updated;
                    });
                });
                return undefined;
            })
            .catch((error) => {
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Load Failed',
                    message: error.body ? error.body.message : error.message,
                    variant: 'error'
                }));
            })
            .finally(() => {
                this.isLoadingLogs = false;
                this.isNamingLogs = false;
                this.isLoadingMore = false;
            });
    }

    /** Merges naming/classification info back onto a log row object. */
    applyLogInfo(log, info) {
        return {
            ...log,
            displayName: info.name || log.operation,
            statusLabel: info.hasError === true ? 'Error' : info.hasError === false ? 'Clean' : '',
            statusStyle: info.hasError === true ? BADGE_ERROR : info.hasError === false ? BADGE_CLEAN : ''
        };
    }

    // ─── Ollama naming ───────────────────────────────────────────────────────

    /**
     * Parses the first ~1000 bytes of a log to extract a structured summary and
     * determine whether a FATAL_ERROR is present.
     */
    buildLogInfo(snippet, operation) {
        const lines = snippet.split('\n');
        let hasFatalError = false;
        let fatalMessage = '';
        const codeUnits = [];

        for (const line of lines) {
            if (line.includes('FATAL_ERROR')) {
                hasFatalError = true;
                const parts = line.split('|');
                fatalMessage = parts[parts.length - 1].trim();
            }
            if ((line.includes('CODE_UNIT_STARTED') || line.includes('METHOD_ENTRY')) && codeUnits.length < 4) {
                const parts = line.split('|');
                const last = parts[parts.length - 1].trim();
                if (/^[A-Z][a-zA-Z0-9_]+\./.test(last) && !codeUnits.includes(last)) {
                    codeUnits.push(last);
                }
            }
        }

        const summary = [
            'Operation: ' + operation,
            'Fatal error: ' + (hasFatalError ? fatalMessage || 'yes' : 'none'),
            'Code units: ' + (codeUnits.length ? codeUnits.join(', ') : 'unknown')
        ].join('\n');

        return { hasFatalError, summary };
    }

    /**
     * Returns a Promise resolving to {name: string|null, hasError: boolean|null}.
     */
    nameAndClassifyLog(logId, operation) {
        return getLogSnippet({ logId })
            .then((snippet) => {
                const { hasFatalError, summary } = this.buildLogInfo(snippet, operation || '');
                const system =
                    'You are a log titler. Given structured facts about a Salesforce Apex debug log execution, ' +
                    'respond with ONLY a Title Case title of 3-6 words describing what happened. ' +
                    'If "Fatal error" is "none", this is a successful execution — do NOT invent an error in the title. ' +
                    'Base the title on the Operation and Code units fields. ' +
                    'No verbs, no punctuation, no articles unless needed. Maximum 50 characters. ' +
                    'Success examples: "Recent Log Retrieval", "Contact Trigger Execution", "Batch Job Complete". ' +
                    'Error examples: "Too Many SOQL Queries", "Stack Overflow Error", "Callout After DML".';
                return fetch(OLLAMA_ENDPOINT, {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json' },
                    body: JSON.stringify({ model: OLLAMA_MODEL, system, prompt: 'Log facts:\n' + summary, stream: false })
                }).then((response) => {
                    if (!response || !response.ok) return { name: null, hasError: hasFatalError };
                    return response.json().then((data) => {
                        if (!data?.response) return { name: null, hasError: hasFatalError };
                        let name = data.response.trim().replace(/[.!?,;]+$/, '');
                        if (name.length > 50) name = name.slice(0, 50).replace(/\s+\S*$/, '');
                        return { name: name || null, hasError: hasFatalError };
                    });
                });
            })
            .catch(() => ({ name: null, hasError: null }));
    }

    // ─── Log analysis ────────────────────────────────────────────────────────

    handleAnalyzeLog(event) {
        const logId = event.currentTarget.dataset.logId;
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

    // ─── Log viewer ──────────────────────────────────────────────────────────

    handleViewLog(event) {
        const logId = event.currentTarget.dataset.logId;
        const meta = this.recentLogs.find((l) => l.logId === logId);
        this.isLoadingView = true;
        this.viewedLog = null;

        getLogById({ logId })
            .then((result) => {
                this.viewedLog = {
                    operation: meta ? meta.displayName : logId,
                    formattedDate: meta ? meta.formattedDate : '',
                    logBody: result.logBody
                };
            })
            .catch((error) => {
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Load Failed',
                    message: error.body ? error.body.message : error.message,
                    variant: 'error'
                }));
            })
            .finally(() => {
                this.isLoadingView = false;
            });
    }

    handleCloseLog() {
        this.viewedLog = null;
    }

    handleDownloadLog(event) {
        const logId = event.currentTarget.dataset.logId;
        const meta = this.recentLogs.find((l) => l.logId === logId);

        getLogById({ logId })
            .then((result) => {
                const filename = (meta ? meta.displayName : logId).replace(/[^a-z0-9]/gi, '_') + '.log';
                const blob = new Blob([result.logBody], { type: 'text/plain' });
                const url = URL.createObjectURL(blob);
                const a = document.createElement('a');
                a.href = url;
                a.download = filename;
                document.body.appendChild(a);
                a.click();
                document.body.removeChild(a);
                URL.revokeObjectURL(url);
            })
            .catch((error) => {
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Download Failed',
                    message: error.body ? error.body.message : error.message,
                    variant: 'error'
                }));
            });
    }
}
