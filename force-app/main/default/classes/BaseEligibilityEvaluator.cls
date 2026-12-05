/**
 * Template-method base class: the rules every segment shares (credit score, EMI burden, income, age)
 * live here; subclasses add segment-specific rules in applySegmentRules().
 * All thresholds come from Loan_Eligibility_Rule__mdt, so the risk team changes policy without code.
 */
public abstract with sharing class BaseEligibilityEvaluator implements IEligibilityEvaluator {

    public static final Integer AUTO_ELIGIBLE_SCORE = 80;
    protected Loan_Eligibility_Rule__mdt rule;

    public BaseEligibilityEvaluator(Loan_Eligibility_Rule__mdt rule) {
        this.rule = rule;
    }

    public EligibilityResult evaluate(Loan_Application__c app, Applicant__c applicant, Decimal emi) {
        EligibilityResult result = new EligibilityResult();
        checkCreditScore(applicant, result);
        checkEmiBurden(applicant, emi, result);
        checkIncome(applicant, result);
        checkAge(app, applicant, result);
        applySegmentRules(app, applicant, result);

        if (result.hardFail) {
            result.status = EligibilityResult.NOT_ELIGIBLE;
        } else if (result.needsReview || result.score < AUTO_ELIGIBLE_SCORE) {
            result.status = EligibilityResult.MANUAL_REVIEW;
        } else {
            result.status = EligibilityResult.ELIGIBLE;
        }
        result.score = Math.min(result.score, 100);
        return result;
    }

    /** Segment-specific rules. */
    protected abstract void applySegmentRules(Loan_Application__c app, Applicant__c applicant, EligibilityResult result);

    protected virtual void checkCreditScore(Applicant__c applicant, EligibilityResult result) {
        Decimal score = applicant.Credit_Score__c;
        if (score == null) {
            result.flagForReview('Credit score not yet pulled from bureau');
        } else if (score >= rule.Min_Credit_Score__c) {
            result.addPoints(40, 'Credit score ' + score + ' meets auto-approve level ' + rule.Min_Credit_Score__c);
        } else if (score >= rule.Review_Credit_Score__c) {
            result.addPoints(20, 'Credit score ' + score + ' is in the manual review band');
            result.flagForReview('Credit score below auto-approve level, credit officer must review');
        } else {
            result.fail('Low Credit Score', 'Credit score ' + score + ' is below policy floor ' + rule.Review_Credit_Score__c);
        }
    }

    protected virtual void checkEmiBurden(Applicant__c applicant, Decimal emi, EligibilityResult result) {
        Decimal ratio = EmiCalculator.emiToIncomePercent(emi, applicant.Monthly_Income__c);
        if (ratio == null) {
            result.flagForReview('Monthly income missing, EMI burden not checked');
        } else if (ratio <= rule.Max_EMI_Ratio__c * 0.75) {
            result.addPoints(30, 'EMI is ' + ratio + '% of income (comfortable)');
        } else if (ratio <= rule.Max_EMI_Ratio__c) {
            result.addPoints(15, 'EMI is ' + ratio + '% of income (within cap ' + rule.Max_EMI_Ratio__c + '%)');
        } else {
            result.fail('High EMI Burden', 'EMI is ' + ratio + '% of income, above cap ' + rule.Max_EMI_Ratio__c + '%');
        }
    }

    protected virtual void checkIncome(Applicant__c applicant, EligibilityResult result) {
        Decimal income = applicant.Monthly_Income__c;
        if (income == null) {
            return; // already flagged in EMI check
        }
        if (income >= rule.Min_Monthly_Income__c * 2) {
            result.addPoints(20, 'Income is at least twice the minimum');
        } else if (income >= rule.Min_Monthly_Income__c) {
            result.addPoints(10, 'Income meets minimum ' + rule.Min_Monthly_Income__c);
        } else {
            result.fail('Insufficient Income', 'Income ' + income + ' is below minimum ' + rule.Min_Monthly_Income__c);
        }
    }

    protected virtual void checkAge(Loan_Application__c app, Applicant__c applicant, EligibilityResult result) {
        Decimal age = applicant.Age__c;
        if (age == null) {
            result.flagForReview('Date of birth missing');
            return;
        }
        Decimal ageAtMaturity = age + (app.Tenure_Months__c == null ? 0 : app.Tenure_Months__c / 12);
        if (age < rule.Min_Age__c) {
            result.fail('Age Criteria Not Met', 'Age ' + age + ' is below minimum ' + rule.Min_Age__c);
        } else if (ageAtMaturity > rule.Max_Age__c) {
            result.fail('Age Criteria Not Met', 'Age at loan maturity ' + ageAtMaturity.setScale(1) + ' exceeds ' + rule.Max_Age__c);
        } else {
            result.addPoints(10, 'Age within policy for the full tenure');
        }
    }
}
