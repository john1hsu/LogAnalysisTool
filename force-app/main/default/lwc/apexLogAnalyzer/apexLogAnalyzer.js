import { LightningElement, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import triggerTooManySOQLQueries from '@salesforce/apex/ExceptionGeneratorController.triggerTooManySOQLQueries';
import triggerCalloutAfterDml from '@salesforce/apex/ExceptionGeneratorController.triggerCalloutAfterDml';
import triggerStackOverflow from '@salesforce/apex/ExceptionGeneratorController.triggerStackOverflow';
import getRecentLogs from '@salesforce/apex/ExceptionGeneratorController.getRecentLogs';
import getLogById from '@salesforce/apex/ExceptionGeneratorController.getLogById';
import getLogSnippet from '@salesforce/apex/ExceptionGeneratorController.getLogSnippet';
import enableTraceFlag from '@salesforce/apex/ExceptionGeneratorController.enableTraceFlag';
import dispatchFixWorkflow from '@salesforce/apex/GitHubController.dispatchFixWorkflow';

const OLLAMA_ENDPOINT = 'http://localhost:11435/api/generate';
const OLLAMA_MODEL = 'llama3.2:3b';

export default class ApexLogAnalyzer extends LightningElement {
    @track analysisResult;
    @track isAnalyzing = false;
    @track isLoadingLogs = false;
    @track recentLogs;
    @track findingResult;   // parsed JSON from Ollama: {error, evidence, explanation}
    @track logClassNames = []; // all Apex class names extracted from the raw log body
    @track prLink;
    @track isDispatching = false;
    @track viewedLog = null;  // {operation, formattedDate, logBody} shown in the viewer modal
    @track isLoadingView = false;
    @track isNamingLogs = false;

    get hasViewedLog() {
        return !!this.viewedLog;
    }

    get ollamaModel() {
        return OLLAMA_MODEL;
    }

    get hasFinding() {
        return !!this.findingResult;
    }

    get findingClassesDisplay() {
        return this.logClassNames.join(', ');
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

    // ~12 000 chars ≈ 3 000 tokens, leaving headroom for system prompt + response in a 4 096-token context window
    static MAX_FULL_LOG_CHARS = 12000;

    /**
     * Extracts meaningful signals from the raw log snippet so Ollama receives
     * clean structured facts instead of confusing raw event lines.
     */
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
                    body: JSON.stringify({ model: OLLAMA_MODEL, system, prompt, stream: false })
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

    /**
     * Scans the full raw log body and returns a deduplicated array of every
     * Apex class name found in code-unit / method / exception event lines.
     * Patterns like "ClassName.methodName" appear after the last "|" delimiter
     * in events such as CODE_UNIT_STARTED, METHOD_ENTRY, EXCEPTION_THROWN, etc.
     * The Python script will silently skip any name that has no .cls file on
     * disk, so it is safe to be liberal here.
     */
    extractAllClassNames(logBody) {
        const seen = new Set();
        // Match an uppercase-starting identifier immediately followed by a dot
        // and another identifier, preceded by a pipe — the standard log format.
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
        return logBody
            .split('\n')
            .filter((line) => ERROR_PATTERN.test(line))
            .join('\n');
    }

    parseOllamaJson(raw) {
        let text = raw.trim();
        // Strip markdown fences
        if (text.startsWith('```')) {
            const parts = text.split('```');
            text = parts.length >= 3 ? parts[1].replace(/^json\s*/, '') : parts[parts.length - 1];
            text = text.trim();
        }
        return JSON.parse(text);
    }

    handleAnalyzeLog(event) {
        const logId = event.target.dataset.logId;
        this.isAnalyzing = true;
        this.analysisResult = null;
        this.findingResult = null;
        this.logClassNames = [];
        this.prLink = null;

        getLogById({ logId })
            .then((result) => {
                const logBody = result.logBody;
                // Extract class names from the full log before any truncation.
                this.logClassNames = this.extractAllClassNames(logBody);
                const isTruncated = logBody.length > ApexLogAnalyzer.MAX_FULL_LOG_CHARS;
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

                const prompt = logContent + '\n\nExtract the exception, stack trace, and raw facts. Output JSON only.';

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
                        `Ensure Ollama is running and the proxy is started with: npm run ollama:proxy`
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
                } catch (e) {
                    // JSON parse failed — show raw response as plain text fallback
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

    handleCreateFixPr() {
        if (!this.findingResult) return;
        this.isDispatching = true;
        this.prLink = null;

        // Compose a factual observations report for Claude — no diagnosis, just raw facts.
        const observationsReport = [
            this.findingResult.exception ? `Exception: ${this.findingResult.exception}` : null,
            this.findingResult.stack_trace ? `Stack trace:\n${this.findingResult.stack_trace}` : null,
            this.findingResult.observations ? `Other observations:\n${this.findingResult.observations}` : null
        ].filter(Boolean).join('\n\n');

        dispatchFixWorkflow({
            classNames: JSON.stringify(this.logClassNames),
            errorFinding: observationsReport
        })
            .then((actionsUrl) => {
                this.prLink = actionsUrl;
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Fix Requested',
                        message: 'GitHub Actions workflow triggered. A PR will be opened shortly.',
                        variant: 'success'
                    })
                );
            })
            .catch((error) => {
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Dispatch Failed',
                        message: error.body ? error.body.message : error.message,
                        variant: 'error'
                    })
                );
            })
            .finally(() => {
                this.isDispatching = false;
            });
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
