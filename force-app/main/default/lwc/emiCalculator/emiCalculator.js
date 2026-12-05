import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import getLoanSnapshot from '@salesforce/apex/EmiCalculatorController.getLoanSnapshot';
import updateLoanTerms from '@salesforce/apex/EmiCalculatorController.updateLoanTerms';

const AMOUNT_STEP = 10000;
const TENURE_STEP = 6;
const MIN_TENURE = 6;

/**
 * Controller (JS) of the EMI Calculator. Model = Loan_Application__c via EmiCalculatorController (Apex),
 * View = emiCalculator.html. The EMI maths mirror EmiCalculator.cls so the screen matches the server.
 */
export default class EmiCalculator extends LightningElement {
    @api recordId;

    snapshot;
    error;
    amount;
    tenure;
    isSaving = false;
    wiredResult;

    @wire(getLoanSnapshot, { recordId: '$recordId' })
    wiredSnapshot(result) {
        this.wiredResult = result;
        const { data, error } = result;
        if (data) {
            this.snapshot = data;
            this.amount = data.loanAmount;
            this.tenure = data.tenureMonths;
            this.error = undefined;
        } else if (error) {
            this.error = this.reduceError(error);
            this.snapshot = undefined;
        } else if (data === null) {
            this.snapshot = null; // record not found or not shared
        }
    }

    // ---------- UI state ----------
    get isLoading() {
        return !this.wiredResult || (!this.wiredResult.data && !this.wiredResult.error && this.wiredResult.data !== null);
    }
    get hasError() {
        return !!this.error;
    }
    get isEmpty() {
        return !this.isLoading && !this.hasError && (!this.snapshot || !this.snapshot.productName);
    }
    get isReady() {
        return !this.isLoading && !this.hasError && !this.isEmpty;
    }
    get isLocked() {
        return this.snapshot && !this.snapshot.editable;
    }
    get saveDisabled() {
        return this.isSaving || this.isLocked || !this.isDirty;
    }
    get isDirty() {
        return this.snapshot && (Number(this.amount) !== Number(this.snapshot.loanAmount)
            || Number(this.tenure) !== Number(this.snapshot.tenureMonths));
    }

    // ---------- slider bounds ----------
    get minAmount() { return this.snapshot?.minAmount ?? 0; }
    get maxAmount() { return this.snapshot?.maxAmount ?? 0; }
    get amountStep() { return AMOUNT_STEP; }
    get minTenure() { return MIN_TENURE; }
    get maxTenure() { return this.snapshot?.maxTenure ?? 60; }
    get tenureStep() { return TENURE_STEP; }

    // ---------- calculations ----------
    get emi() {
        const p = Number(this.amount);
        const n = Number(this.tenure);
        const annualRate = Number(this.snapshot?.interestRate ?? 0);
        if (!p || !n) {
            return 0;
        }
        if (!annualRate) {
            return Math.round((p / n) * 100) / 100;
        }
        const r = annualRate / 12 / 100;
        const factor = Math.pow(1 + r, n);
        return Math.round(((p * r * factor) / (factor - 1)) * 100) / 100;
    }
    get totalPayable() {
        return Math.round(this.emi * Number(this.tenure) * 100) / 100;
    }
    get totalInterest() {
        return Math.round((this.totalPayable - Number(this.amount)) * 100) / 100;
    }
    get ratioPercent() {
        const income = Number(this.snapshot?.monthlyIncome);
        return income ? Math.round((this.emi / income) * 1000) / 10 : null;
    }
    get hasIncome() {
        return this.ratioPercent !== null;
    }
    get affordability() {
        const ratio = this.ratioPercent;
        const cap = Number(this.snapshot?.maxEmiRatio ?? 50);
        if (ratio === null) {
            return { label: 'Income not captured', css: 'slds-badge' };
        }
        if (ratio <= cap * 0.75) {
            return { label: 'Comfortable', css: 'slds-badge slds-theme_success' };
        }
        if (ratio <= cap) {
            return { label: 'Within policy limit', css: 'slds-badge slds-theme_warning' };
        }
        return { label: `Exceeds ${cap}% policy cap`, css: 'slds-badge slds-theme_error' };
    }
    get ratioBarStyle() {
        const pct = Math.min(this.ratioPercent ?? 0, 100);
        return `width: ${pct}%`;
    }
    get ratioBarClass() {
        const cap = Number(this.snapshot?.maxEmiRatio ?? 50);
        const ratio = this.ratioPercent ?? 0;
        if (ratio > cap) return 'bar bar_red';
        if (ratio > cap * 0.75) return 'bar bar_amber';
        return 'bar bar_green';
    }

    // ---------- handlers ----------
    handleAmountChange(event) {
        this.amount = Number(event.target.value);
    }
    handleTenureChange(event) {
        this.tenure = Number(event.target.value);
    }
    handleReset() {
        this.amount = this.snapshot.loanAmount;
        this.tenure = this.snapshot.tenureMonths;
    }

    async handleSave() {
        this.isSaving = true;
        try {
            const status = await updateLoanTerms({
                recordId: this.recordId,
                loanAmount: this.amount,
                tenureMonths: this.tenure
            });
            this.dispatchEvent(new ShowToastEvent({
                title: 'Loan terms updated',
                message: `New EMI saved. Eligibility re-checked: ${status || 'pending'}.`,
                variant: status === 'Not Eligible' ? 'warning' : 'success'
            }));
            // Refresh both this component (Apex cache) and the standard record page (LDS cache).
            await refreshApex(this.wiredResult);
            await notifyRecordUpdateAvailable([{ recordId: this.recordId }]);
        } catch (e) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Could not save loan terms',
                message: this.reduceError(e),
                variant: 'error',
                mode: 'sticky'
            }));
        } finally {
            this.isSaving = false;
        }
    }

    reduceError(error) {
        if (Array.isArray(error?.body)) {
            return error.body.map((e) => e.message).join(', ');
        }
        return error?.body?.message || error?.message || 'Unknown error';
    }
}
