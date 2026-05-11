import { LightningElement, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import triggerTooManySOQLQueries from '@salesforce/apex/ExceptionGeneratorController.triggerTooManySOQLQueries';
import triggerCalloutAfterDml from '@salesforce/apex/ExceptionGeneratorController.triggerCalloutAfterDml';
import triggerStackOverflow from '@salesforce/apex/ExceptionGeneratorController.triggerStackOverflow';
import getLatestLog from '@salesforce/apex/ExceptionGeneratorController.getLatestLog';
import enableTraceFlag from '@salesforce/apex/ExceptionGeneratorController.enableTraceFlag';

const OLLAMA_ENDPOINT = 'http://localhost:11435/api/generate';
const OLLAMA_MODEL = 'llama3.2:3b';

export default class ApexLogAnalyzer extends LightningElement {
    @track analysisResult;
    @track isAnalyzing = false;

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

    handleAnalyzeLog() {
        this.isAnalyzing = true;
        this.analysisResult = null;

        getLatestLog()
            .then((result) => {
                const prompt =
                    'You are a Salesforce expert. Analyze the following Apex log, identify any errors or exceptions, and explain their root cause in clear, concise language:\n\n' +
                    result.logBody;

                return fetch(OLLAMA_ENDPOINT, {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json' },
                    body: JSON.stringify({
                        model: OLLAMA_MODEL,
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
                if (!response.ok) {
                    return response.text().then((body) => {
                        throw new Error(`Ollama returned HTTP ${response.status}: ${body}`);
                    });
                }
                return response.json();
            })
            .then((data) => {
                this.analysisResult = data.response;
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

    handleDownloadLog() {
        getLatestLog()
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
                        message: error.body.message,
                        variant: 'error'
                    })
                );
            });
    }
}
