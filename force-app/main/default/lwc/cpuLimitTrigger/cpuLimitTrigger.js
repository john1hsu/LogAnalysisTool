import { LightningElement } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import triggerCpuLimitExceeded from '@salesforce/apex/CpuLimitExceededGenerator.triggerCpuLimitExceeded';

export default class CpuLimitTrigger extends LightningElement {
    handleTrigger() {
        triggerCpuLimitExceeded()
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
}
