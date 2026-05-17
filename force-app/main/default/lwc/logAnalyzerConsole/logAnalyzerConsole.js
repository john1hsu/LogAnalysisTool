import { LightningElement, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getLogsPage from '@salesforce/apex/ExceptionGeneratorController.getLogsPage';
import getLogById from '@salesforce/apex/ExceptionGeneratorController.getLogById';
import getLogSnippet from '@salesforce/apex/ExceptionGeneratorController.getLogSnippet';
import enableTraceFlag from '@salesforce/apex/ExceptionGeneratorController.enableTraceFlag';
import dispatchFixWorkflow from '@salesforce/apex/GitHubController.dispatchFixWorkflow';

const OLLAMA_ENDPOINT = 'http://localhost:11435/api/generate';
const OLLAMA_MODEL = 'llama3.2:3b';
const PAGE_SIZE = 10;
const MAX_FULL_LOG_CHARS = 12000;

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

    @track analysisResult = null;
    @track findingResult = null;
    @track logClassNames = [];
    @track isAnalyzing = false;
    @track prLink = null;
    @track isDispatching = false;

    get ollamaModel() { return OLLAMA_MODEL; }
    get hasViewedLog() { return !!this.viewedLog; }
    get hasFinding() { return !!this.findingResult; }
    get hasAnalysis() { return !!this.analysisResult; }
    get hasLogs() { return this.recentLogs && this.recentLogs.length > 0; }
    get findingClassesDisplay() { return this.logClassNames.join(', '); }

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

    extractAllClassNames(logBody) {
        const seen = new Set();
        const CLASS_PATTERN = /\|([A-Z][a-zA-Z0-9_]+)\.[a-zA-Z0-9_<]/g;
        for (const line of logBody.split('\n')) {
            CLASS_PATTERN.lastIndex = 0;
            let match;
            while ((match = CLASS_PATTERN.exec(line)) !== null) {
                seen.add(match[1]);
            }
        }
        return [...seen];
    }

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
        return logBody.split('\n').filter((line) => ERROR_PATTERN.test(line)).join('\n');
    }

    parseOllamaJson(raw) {
        let text = raw.trim();
        if (text.startsWith('```')) {
            const parts = text.split('```');
            text = parts.length >= 3 ? parts[1].replace(/^json\s*/, '') : parts[parts.length - 1];
            text = text.trim();
        }
        return JSON.parse(text);
    }

    handleAnalyzeLog(event) {
        const logId = event.currentTarget.dataset.logId;
        this.isAnalyzing = true;
        this.analysisResult = null;
        this.findingResult = null;
        this.logClassNames = [];
        this.prLink = null;

        getLogById({ logId })
            .then((result) => {
                const logBody = result.logBody;
                this.logClassNames = this.extractAllClassNames(logBody);
                const isTruncated = logBody.length > MAX_FULL_LOG_CHARS;
                let logContent;

                if (!isTruncated) {
                    logContent = 'FULL DEBUG LOG:\n' + logBody;
                } else {
                    const errorLines = this.extractErrorLines(logBody);
                    if (!errorLines) {
                        this.analysisResult = 'No errors or exceptions detected in this log. The operation completed successfully.';
                        this.isAnalyzing = false;
                        return Promise.resolve(null);
                    }
                    logContent = 'KEY LOG LINES (log was too large to send in full — error lines extracted):\n' + errorLines;
                }

                const system =
                    'You are a log data extractor. Extract verbatim text from a Salesforce Apex debug log. ' +
                    'Output ONLY a JSON object with these three fields:\n' +
                    '  "exception": copy the exact exception class and message string as it appears in the log, or null\n' +
                    '  "stack_trace": copy the exact stack trace lines as they appear in the log, or null\n' +
                    '  "observations": a bullet list of raw facts copied from the log — include: exact line numbers, ' +
                    'exact limit counts (e.g. "SOQL queries: 101 of 100"), exact DML counts, exact class and method names from the stack, ' +
                    'exact timestamps. Copy text verbatim. No sentences, no analysis, no explanations.\n' +
                    'Example output:\n' +
                    '{"exception":"System.LimitException: Too many SOQL queries: 101","stack_trace":"Class.MyService.doWork: line 42\\nClass.MyController.run: line 10","observations":"- SOQL queries: 101 of 100\\n- Line 42: MyService.doWork\\n- Line 10: MyController.run"}\n' +
                    'If no exception is found: {"exception":null,"stack_trace":null,"observations":"No exception found."}';

                return fetch(OLLAMA_ENDPOINT, {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json' },
                    body: JSON.stringify({
                        model: OLLAMA_MODEL,
                        system,
                        prompt: logContent + '\n\nExtract the exception, stack trace, and raw facts. Output JSON only.',
                        stream: false
                    })
                }).catch((fetchError) => {
                    throw new Error(
                        `Network error connecting to Ollama at ${OLLAMA_ENDPOINT}: ${fetchError.message}. ` +
                        'Ensure Ollama is running and the proxy is started with: npm run ollama:proxy'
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
                if (data === null) return;
                let finding;
                try {
                    finding = this.parseOllamaJson(data.response);
                } catch {
                    this.analysisResult = data.response;
                    return;
                }
                if (!finding.exception) {
                    this.analysisResult = 'No errors or exceptions detected in this log. The operation completed successfully.';
                } else {
                    this.findingResult = finding;
                }
            })
            .catch((error) => {
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Analysis Failed',
                    message: error.body ? error.body.message : error.message,
                    variant: 'error'
                }));
            })
            .finally(() => {
                this.isAnalyzing = false;
            });
    }

    handleCreateFixPr() {
        if (!this.findingResult) return;
        this.isDispatching = true;
        this.prLink = null;

        const f = this.findingResult;
        const observationsReport = [
            f.exception ? `Exception: ${f.exception}` : null,
            f.stack_trace ? `Stack trace:\n${f.stack_trace}` : null,
            f.observations ? `Other observations:\n${f.observations}` : null
        ].filter(Boolean).join('\n\n');

        dispatchFixWorkflow({ classNames: JSON.stringify(this.logClassNames), errorFinding: observationsReport })
            .then((actionsUrl) => {
                this.prLink = actionsUrl;
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Fix Requested',
                    message: 'GitHub Actions workflow triggered. A PR will be opened shortly.',
                    variant: 'success'
                }));
            })
            .catch((error) => {
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Dispatch Failed',
                    message: error.body ? error.body.message : error.message,
                    variant: 'error'
                }));
            })
            .finally(() => {
                this.isDispatching = false;
            });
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
