import { LightningElement, api, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

// Per-event-type row background and badge colour
const EVENT_STYLES = {
    FATAL_ERROR:         { row: 'background:#fff1f0', badge: 'background:#c23934;color:white' },
    EXCEPTION_THROWN:    { row: 'background:#fff1f0', badge: 'background:#c23934;color:white' },
    SOQL_EXECUTE_BEGIN:  { row: 'background:#e8f4fd', badge: 'background:#0070d2;color:white' },
    SOQL_EXECUTE_END:    { row: 'background:#e8f4fd', badge: 'background:#0070d2;color:white' },
    SOQL_EXECUTE_EXPLAIN:{ row: 'background:#e8f4fd', badge: 'background:#0070d2;color:white' },
    DML_BEGIN:           { row: 'background:#fff8f0', badge: 'background:#e07b00;color:white' },
    DML_END:             { row: 'background:#fff8f0', badge: 'background:#e07b00;color:white' },
    DML_OPERATION_BEGIN: { row: 'background:#fff8f0', badge: 'background:#e07b00;color:white' },
    USER_DEBUG:          { row: 'background:#f0fbf8', badge: 'background:#04844b;color:white' },
    LIMIT_USAGE_FOR_NS:  { row: 'background:#f8f4ff', badge: 'background:#7526b8;color:white' },
    METHOD_ENTRY:        { row: 'background:#f8f8f8', badge: 'background:#706e6b;color:white' },
    METHOD_EXIT:         { row: 'background:#f8f8f8', badge: 'background:#706e6b;color:white' },
    CODE_UNIT_STARTED:   { row: 'background:#f8f8f8', badge: 'background:#706e6b;color:white' },
    CODE_UNIT_FINISHED:  { row: 'background:#f8f8f8', badge: 'background:#706e6b;color:white' }
};
const DEFAULT_STYLE = { row: '', badge: 'background:#dddbda;color:#333' };
const BADGE_BASE = ';padding:1px 6px;border-radius:3px;font-size:0.65rem;font-weight:700;white-space:nowrap';
const MAX_TABLE_ROWS = 2000;

export default class LogViewerModal extends LightningElement {
    @track _isTableView = false;

    _log = null;
    _parsedLines = [];
    _totalLineCount = 0;

    @api
    set log(value) {
        this._log = value;
        if (value?.logBody) {
            const lines = value.logBody.split('\n').filter((l) => l.trim());
            this._totalLineCount = lines.length;
            this._parsedLines = lines.slice(0, MAX_TABLE_ROWS).map((line, index) => {
                const parts = line.split('|');
                const timestamp = parts[0]?.trim() || '';
                const eventType = parts[1]?.trim() || '';
                const detail = parts.slice(2).join(' | ').trim();
                const styles = EVENT_STYLES[eventType] || DEFAULT_STYLE;
                return {
                    id: String(index),
                    timestamp,
                    eventType,
                    detail,
                    rowStyle: styles.row,
                    badgeStyle: styles.badge + BADGE_BASE
                };
            });
        } else {
            this._parsedLines = [];
            this._totalLineCount = 0;
        }
    }
    get log() { return this._log; }

    get isTableView() { return this._isTableView; }
    get isRawView() { return !this._isTableView; }
    get toggleLabel() { return this._isTableView ? 'Raw View' : 'Table View'; }
    get toggleIcon() { return this._isTableView ? 'utility:list' : 'utility:table'; }
    get parsedLines() { return this._parsedLines; }
    get isTruncated() { return this._totalLineCount > MAX_TABLE_ROWS; }
    get shownCount() { return this._parsedLines.length; }
    get totalCount() { return this._totalLineCount; }

    handleToggleView() {
        this._isTableView = !this._isTableView;
    }

    handleCopy() {
        if (!this._log?.logBody) return;
        navigator.clipboard.writeText(this._log.logBody)
            .then(() => {
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Copied',
                    message: 'Log copied to clipboard.',
                    variant: 'success'
                }));
            })
            .catch(() => {
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Copy Failed',
                    message: 'Could not copy to clipboard. Try selecting the text manually.',
                    variant: 'warning'
                }));
            });
    }

    handleClose() {
        this.dispatchEvent(new CustomEvent('close'));
    }
}
