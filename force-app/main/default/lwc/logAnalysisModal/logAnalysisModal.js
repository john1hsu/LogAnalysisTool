import { LightningElement, api, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getLogById from '@salesforce/apex/ExceptionGeneratorController.getLogById';
import dispatchFixWorkflow from '@salesforce/apex/GitHubController.dispatchFixWorkflow';
import generate from '@salesforce/apex/BedrockController.generate';

const BEDROCK_MODEL = 'Claude Sonnet 4.6';
const MAX_FULL_LOG_CHARS = 12000;

export default class LogAnalysisModal extends LightningElement {
    /** { operation, formattedDate } — shown in the modal header */
    @api logMeta = {};

    @track isAnalyzing = false;
    @track findingResult = null;
    @track analysisResult = null;
    @track logClassNames = [];
    @track isDispatching = false;
    @track prLink = null;

    _logId = null;

    @api
    set logId(value) {
        this._logId = value;
        if (value) {
            this._runAnalysis(value);
        }
    }
    get logId() { return this._logId; }

    get bedrockModel() { return BEDROCK_MODEL; }
    get hasFinding() { return !!this.findingResult; }
    get hasAnalysisResult() { return !this.isAnalyzing && !!this.analysisResult; }
    get findingClassesDisplay() { return this.logClassNames.join(', '); }
    get modalTitle() { return this.logMeta?.operation || 'Log Analysis'; }
    get modalDate() { return this.logMeta?.formattedDate || ''; }

    // ─── Analysis pipeline ───────────────────────────────────────────────────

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

    parseBedrockJson(raw) {
        let text = raw.trim();
        if (text.startsWith('```')) {
            const parts = text.split('```');
            text = parts.length >= 3 ? parts[1].replace(/^json\s*/, '') : parts[parts.length - 1];
            text = text.trim();
        }
        return JSON.parse(text);
    }

    _runAnalysis(logId) {
        this.isAnalyzing = true;
        this.findingResult = null;
        this.analysisResult = null;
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
                        return null;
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

                return generate({
                    systemPrompt: system,
                    prompt: logContent + '\n\nExtract the exception, stack trace, and raw facts. Output JSON only.',
                    maxTokens: 1024
                });
            })
            .then((text) => {
                if (text === null || text === undefined) return;
                let finding;
                try {
                    finding = this.parseBedrockJson(text);
                } catch {
                    this.analysisResult = text;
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
                this.handleClose();
            })
            .finally(() => {
                this.isAnalyzing = false;
            });
    }

    // ─── Create Fix PR ───────────────────────────────────────────────────────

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

    // ─── Close ───────────────────────────────────────────────────────────────

    handleClose() {
        this.dispatchEvent(new CustomEvent('close'));
    }
}
