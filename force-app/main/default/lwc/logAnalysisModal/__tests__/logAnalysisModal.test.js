import { createElement } from 'lwc';
import LogAnalysisModal from 'c/logAnalysisModal';
import getLogForAnalysis from '@salesforce/apex/ExceptionGeneratorController.getLogForAnalysis';
import generate from '@salesforce/apex/BedrockController.generate';

jest.mock(
    '@salesforce/apex/ExceptionGeneratorController.getLogForAnalysis',
    () => ({ default: jest.fn() }),
    { virtual: true }
);
jest.mock(
    '@salesforce/apex/GitHubController.dispatchFixWorkflow',
    () => ({ default: jest.fn() }),
    { virtual: true }
);
jest.mock(
    '@salesforce/apex/BedrockController.generate',
    () => ({ default: jest.fn() }),
    { virtual: true }
);

const EXCEPTION_LINE =
    'FATAL_ERROR|System.LimitException: Too many SOQL queries: 101';

const FINDING_JSON = JSON.stringify({
    exception: 'System.LimitException: Too many SOQL queries: 101',
    stack_trace: 'Class.MyService.doWork: line 42',
    observations: '- SOQL queries: 101 of 100'
});

function flushPromises() {
    return new Promise((resolve) => process.nextTick(resolve));
}

function buildElement(logId = '07L000000000001AAA') {
    const element = createElement('c-log-analysis-modal', {
        is: LogAnalysisModal
    });
    element.logId = logId;
    document.body.appendChild(element);
    return element;
}

describe('c-log-analysis-modal', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('reports a clean log without calling Bedrock when the server finds no error lines', async () => {
        getLogForAnalysis.mockResolvedValue({
            logContent: 'CODE_UNIT_STARTED|MyController.run',
            isTruncated: false,
            isFiltered: false,
            hasErrorLines: false
        });

        const element = buildElement();
        await flushPromises();

        expect(generate).not.toHaveBeenCalled();
        const alert = element.shadowRoot.querySelector(
            '.slds-notify_alert span'
        );
        expect(alert.textContent).toContain('No errors or exceptions detected');
    });

    it('labels the prompt as a full log and shows no notice when nothing was truncated', async () => {
        getLogForAnalysis.mockResolvedValue({
            logContent: EXCEPTION_LINE,
            isTruncated: false,
            isFiltered: false,
            hasErrorLines: true
        });
        generate.mockResolvedValue(FINDING_JSON);

        const element = buildElement();
        await flushPromises();

        expect(generate.mock.calls[0][0].prompt).toContain('FULL DEBUG LOG:');
        expect(
            element.shadowRoot.querySelector('.log-scope-notice')
        ).toBeNull();
    });

    it('tells the user only the head and tail were analyzed for a large log', async () => {
        getLogForAnalysis.mockResolvedValue({
            logContent:
                'head\n... [900000 bytes omitted] ...\n' + EXCEPTION_LINE,
            isTruncated: true,
            isFiltered: false,
            hasErrorLines: true
        });
        generate.mockResolvedValue(FINDING_JSON);

        const element = buildElement();
        await flushPromises();

        expect(generate.mock.calls[0][0].prompt).toContain('PARTIAL DEBUG LOG');
        const notice = element.shadowRoot.querySelector('.log-scope-notice');
        expect(notice.textContent).toContain('beginning and end');
    });

    it('tells the user only error lines were analyzed when the server filtered the log', async () => {
        getLogForAnalysis.mockResolvedValue({
            logContent: EXCEPTION_LINE,
            isTruncated: true,
            isFiltered: true,
            hasErrorLines: true
        });
        generate.mockResolvedValue(FINDING_JSON);

        const element = buildElement();
        await flushPromises();

        expect(generate.mock.calls[0][0].prompt).toContain('KEY LOG LINES');
        const notice = element.shadowRoot.querySelector('.log-scope-notice');
        expect(notice.textContent).toContain('error lines');
    });

    it('renders the exception returned by the model', async () => {
        getLogForAnalysis.mockResolvedValue({
            logContent: EXCEPTION_LINE,
            isTruncated: false,
            isFiltered: false,
            hasErrorLines: true
        });
        generate.mockResolvedValue(FINDING_JSON);

        const element = buildElement();
        await flushPromises();

        const blocks = element.shadowRoot.querySelectorAll('pre');
        expect(blocks[0].textContent).toContain('Too many SOQL queries: 101');
    });
});
