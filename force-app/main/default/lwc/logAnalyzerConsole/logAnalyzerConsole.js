import { LightningElement, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getLogsPage from '@salesforce/apex/ExceptionGeneratorController.getLogsPage';
import getLogById from '@salesforce/apex/ExceptionGeneratorController.getLogById';
import getFullLog from '@salesforce/apex/ExceptionGeneratorController.getFullLog';
import getLogSnippet from '@salesforce/apex/ExceptionGeneratorController.getLogSnippet';
import enableTraceFlag from '@salesforce/apex/ExceptionGeneratorController.enableTraceFlag';
import generate from '@salesforce/apex/BedrockController.generate';

const BEDROCK_MODEL = 'Claude Sonnet 4.6';
const PAGE_SIZE = 10;

const BADGE_ERROR =
    'background:#c23934;color:white;border-radius:4px;padding:1px 8px;font-size:0.7rem;font-weight:700';
const BADGE_CLEAN =
    'background:#04844b;color:white;border-radius:4px;padding:1px 8px;font-size:0.7rem;font-weight:700';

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

    get bedrockModel() {
        return BEDROCK_MODEL;
    }
    get hasViewedLog() {
        return !!this.viewedLog;
    }
    get hasAnalyzedLog() {
        return !!this.analyzedLogId;
    }
    get hasLogs() {
        return this.recentLogs && this.recentLogs.length > 0;
    }

    connectedCallback() {
        enableTraceFlag().catch(() => {}); // best-effort; silently ignore if already set
        this.loadPage();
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
                            this.nameAndClassifyLog(
                                log.logId,
                                log.operation
                            ).then((info) => this.applyLogInfo(log, info))
                        )
                    ).then((results) => {
                        this.recentLogs = results.map((r) => {
                            return r.status === 'fulfilled'
                                ? r.value
                                : r.reason;
                        });
                    });
                }

                // Load More: append placeholders immediately, name in the background.
                this.isLoadingMore = false;
                const startIdx = this.recentLogs.length;
                this.recentLogs = [...this.recentLogs, ...mapped];
                mapped.forEach((log, i) => {
                    this.nameAndClassifyLog(log.logId, log.operation).then(
                        (info) => {
                            const updated = [...this.recentLogs];
                            updated[startIdx + i] = this.applyLogInfo(
                                updated[startIdx + i],
                                info
                            );
                            this.recentLogs = updated;
                        }
                    );
                });
                return undefined;
            })
            .catch((error) => {
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Load Failed',
                        message: error.body
                            ? error.body.message
                            : error.message,
                        variant: 'error'
                    })
                );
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
            statusLabel:
                info.hasError === true
                    ? 'Error'
                    : info.hasError === false
                      ? 'Clean'
                      : '',
            statusStyle:
                info.hasError === true
                    ? BADGE_ERROR
                    : info.hasError === false
                      ? BADGE_CLEAN
                      : ''
        };
    }

    // ─── Bedrock naming ──────────────────────────────────────────────────────

    /**
     * Builds the titling summary from the log head. The fatal-error verdict comes
     * from the server, which reads the tail of the log — FATAL_ERROR is written at
     * the end, so it is never present in the head bytes.
     */
    buildLogInfo(snippet, operation) {
        const codeUnits = [];

        for (const line of (snippet.head || '').split('\n')) {
            if (
                (line.includes('CODE_UNIT_STARTED') ||
                    line.includes('METHOD_ENTRY')) &&
                codeUnits.length < 4
            ) {
                const parts = line.split('|');
                const last = parts[parts.length - 1].trim();
                if (
                    /^[A-Z][a-zA-Z0-9_]+\./.test(last) &&
                    !codeUnits.includes(last)
                ) {
                    codeUnits.push(last);
                }
            }
        }

        const hasFatalError = snippet.hasFatalError === true;
        const summary = [
            'Operation: ' + operation,
            'Fatal error: ' +
                (hasFatalError ? snippet.fatalMessage || 'yes' : 'none'),
            'Code units: ' +
                (codeUnits.length ? codeUnits.join(', ') : 'unknown')
        ].join('\n');

        return { hasFatalError, summary };
    }

    /**
     * Returns a Promise resolving to {name: string|null, hasError: boolean|null}.
     */
    nameAndClassifyLog(logId, operation) {
        return getLogSnippet({ logId })
            .then((snippet) => {
                const { hasFatalError, summary } = this.buildLogInfo(
                    snippet,
                    operation || ''
                );
                const system =
                    'You are a log titler. Given structured facts about a Salesforce Apex debug log execution, ' +
                    'respond with ONLY a Title Case title of 3-6 words describing what happened. ' +
                    'If "Fatal error" is "none", this is a successful execution — do NOT invent an error in the title. ' +
                    'Base the title on the Operation and Code units fields. ' +
                    'No verbs, no punctuation, no articles unless needed. Maximum 50 characters. ' +
                    'Success examples: "Recent Log Retrieval", "Contact Trigger Execution", "Batch Job Complete". ' +
                    'Error examples: "Too Many SOQL Queries", "Stack Overflow Error", "Callout After DML".';
                return generate({
                    systemPrompt: system,
                    prompt: 'Log facts:\n' + summary,
                    maxTokens: 64
                }).then((text) => {
                    if (!text) return { name: null, hasError: hasFatalError };
                    let name = text.trim().replace(/[.!?,;]+$/, '');
                    if (name.length > 50)
                        name = name.slice(0, 50).replace(/\s+\S*$/, '');
                    return { name: name || null, hasError: hasFatalError };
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
                    logBody: result.logBody,
                    logLength: result.logLength,
                    bytesFetched: result.bytesFetched,
                    isTruncated: result.isTruncated
                };
            })
            .catch((error) => {
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Load Failed',
                        message: error.body
                            ? error.body.message
                            : error.message,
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
        const logId = event.currentTarget.dataset.logId;
        const meta = this.recentLogs.find((l) => l.logId === logId);

        getFullLog({ logId })
            .then((result) => {
                const filename =
                    (meta ? meta.displayName : logId).replace(
                        /[^a-z0-9]/gi,
                        '_'
                    ) + '.log';
                let contents = result.logBody;

                // A downloaded log that silently omits the failure is worse than one
                // that says so, so record the shortfall in the file itself.
                if (result.isTruncated) {
                    contents +=
                        '\n\n--- TRUNCATED BY LOG ANALYSIS TOOL ---\n' +
                        `Captured ${result.bytesFetched} of ${result.logLength} bytes.\n` +
                        'Download the complete log from Setup \u2192 Debug Logs.\n';
                    this.dispatchEvent(
                        new ShowToastEvent({
                            title: 'Log Truncated',
                            message: `Only the first ${Math.round(result.bytesFetched / 1024)} KB of ${Math.round(result.logLength / 1024)} KB could be downloaded.`,
                            variant: 'warning'
                        })
                    );
                }

                const blob = new Blob([contents], { type: 'text/plain' });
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
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Download Failed',
                        message: error.body
                            ? error.body.message
                            : error.message,
                        variant: 'error'
                    })
                );
            });
    }
}
