import { LightningElement, api, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

// Per-event-type badge colour and card accent border
const EVENT_STYLES = {
    FATAL_ERROR: {
        row: 'background:#fff1f0',
        badge: 'background:#c23934;color:white',
        accent: '#c23934'
    },
    EXCEPTION_THROWN: {
        row: 'background:#fff1f0',
        badge: 'background:#c23934;color:white',
        accent: '#c23934'
    },
    SOQL_EXECUTE_BEGIN: {
        row: 'background:#e8f4fd',
        badge: 'background:#0070d2;color:white',
        accent: '#0070d2'
    },
    SOQL_EXECUTE_END: {
        row: 'background:#e8f4fd',
        badge: 'background:#0070d2;color:white',
        accent: '#0070d2'
    },
    SOQL_EXECUTE_EXPLAIN: {
        row: 'background:#e8f4fd',
        badge: 'background:#0070d2;color:white',
        accent: '#0070d2'
    },
    DML_BEGIN: {
        row: 'background:#fff8f0',
        badge: 'background:#e07b00;color:white',
        accent: '#e07b00'
    },
    DML_END: {
        row: 'background:#fff8f0',
        badge: 'background:#e07b00;color:white',
        accent: '#e07b00'
    },
    DML_OPERATION_BEGIN: {
        row: 'background:#fff8f0',
        badge: 'background:#e07b00;color:white',
        accent: '#e07b00'
    },
    USER_DEBUG: {
        row: 'background:#f0fbf8',
        badge: 'background:#04844b;color:white',
        accent: '#04844b'
    },
    LIMIT_USAGE_FOR_NS: {
        row: 'background:#f8f4ff',
        badge: 'background:#7526b8;color:white',
        accent: '#7526b8'
    },
    METHOD_ENTRY: {
        row: 'background:#f8f8f8',
        badge: 'background:#706e6b;color:white',
        accent: '#706e6b'
    },
    METHOD_EXIT: {
        row: 'background:#f8f8f8',
        badge: 'background:#706e6b;color:white',
        accent: '#706e6b'
    },
    CODE_UNIT_STARTED: {
        row: 'background:#f8f8f8',
        badge: 'background:#706e6b;color:white',
        accent: '#706e6b'
    },
    CODE_UNIT_FINISHED: {
        row: 'background:#f8f8f8',
        badge: 'background:#706e6b;color:white',
        accent: '#706e6b'
    }
};
const DEFAULT_STYLE = {
    row: '',
    badge: 'background:#dddbda;color:#333',
    accent: '#dddbda'
};

const MAX_TABLE_ROWS = 2000;
const PAGE_SIZE = 50;

export default class LogViewerModal extends LightningElement {
    @track _isTableView = false;
    @track _currentPage = 1;

    _log = null;
    _parsedLines = [];
    _totalLineCount = 0;

    @api
    set log(value) {
        this._log = value;
        this._currentPage = 1;
        if (value?.logBody) {
            const lines = value.logBody.split('\n').filter((l) => l.trim());
            this._totalLineCount = lines.length;
            this._parsedLines = lines
                .slice(0, MAX_TABLE_ROWS)
                .map((line, index) => {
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
                        badgeStyle: styles.badge,
                        cardStyle: `${styles.row ? styles.row + ';' : ''}border-left:4px solid ${styles.accent}`
                    };
                });
        } else {
            this._parsedLines = [];
            this._totalLineCount = 0;
        }
    }
    get log() {
        return this._log;
    }

    get isTableView() {
        return this._isTableView;
    }
    get isRawView() {
        return !this._isTableView;
    }
    get toggleLabel() {
        return this._isTableView ? 'Raw View' : 'Card View';
    }
    get toggleIcon() {
        return this._isTableView ? 'utility:list' : 'utility:table';
    }
    /** The card view renders at most MAX_TABLE_ROWS rows of whatever was fetched. */
    get isRowLimited() {
        return this._totalLineCount > MAX_TABLE_ROWS;
    }
    /** The server returned only a window of the log, not the whole file. */
    get isByteTruncated() {
        return this._log?.isTruncated === true;
    }
    get byteTruncationNotice() {
        const shown = Math.round((this._log?.bytesFetched || 0) / 1024);
        const total = Math.round((this._log?.logLength || 0) / 1024);
        return `Showing the first ${shown} KB of this ${total} KB log. Use Analyze to inspect the exception, which is written at the end of the log.`;
    }
    get shownCount() {
        return this._parsedLines.length;
    }
    get totalCount() {
        return this._totalLineCount;
    }
    get totalPages() {
        return Math.max(1, Math.ceil(this._parsedLines.length / PAGE_SIZE));
    }
    get paginatedLines() {
        const start = (this._currentPage - 1) * PAGE_SIZE;
        return this._parsedLines.slice(start, start + PAGE_SIZE);
    }
    get hasPrevPageDisabled() {
        return this._currentPage <= 1;
    }
    get hasNextPageDisabled() {
        return this._currentPage >= this.totalPages;
    }
    get pageInfo() {
        return `Page ${this._currentPage} of ${this.totalPages}`;
    }

    handleToggleView() {
        this._isTableView = !this._isTableView;
        this._currentPage = 1;
    }

    handlePrevPage() {
        if (this._currentPage > 1) this._currentPage -= 1;
    }

    handleNextPage() {
        if (this._currentPage < this.totalPages) this._currentPage += 1;
    }

    handleCopy() {
        if (!this._log?.logBody) return;
        navigator.clipboard
            .writeText(this._log.logBody)
            .then(() => {
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Copied',
                        message: 'Log copied to clipboard.',
                        variant: 'success'
                    })
                );
            })
            .catch(() => {
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Copy Failed',
                        message:
                            'Could not copy to clipboard. Try selecting the text manually.',
                        variant: 'warning'
                    })
                );
            });
    }

    handleClose() {
        this.dispatchEvent(new CustomEvent('close'));
    }
}
