/**
 * Reducing-balance EMI maths, shared by the trigger (eligibility) and the LWC controller
 * so the number a customer sees on screen is exactly the number used for credit decisions.
 *   EMI = P * r * (1 + r)^n / ((1 + r)^n - 1),  r = annual rate / 12 / 100
 */
public with sharing class EmiCalculator {

    public static Decimal calculateEmi(Decimal principal, Decimal annualRatePercent, Decimal tenureMonths) {
        if (principal == null || principal <= 0 || tenureMonths == null || tenureMonths <= 0) {
            return 0;
        }
        if (annualRatePercent == null || annualRatePercent == 0) {
            return (principal / tenureMonths).setScale(2, RoundingMode.HALF_UP);
        }
        Double r = annualRatePercent.doubleValue() / 12 / 100;
        Double factor = Math.pow(1 + r, tenureMonths.intValue());
        Double emi = principal.doubleValue() * r * factor / (factor - 1);
        return Decimal.valueOf(emi).setScale(2, RoundingMode.HALF_UP);
    }

    /** EMI as a percentage of monthly income (FOIR). Returns null when income is unknown. */
    public static Decimal emiToIncomePercent(Decimal emi, Decimal monthlyIncome) {
        if (emi == null || monthlyIncome == null || monthlyIncome <= 0) {
            return null;
        }
        return (emi / monthlyIncome * 100).setScale(2, RoundingMode.HALF_UP);
    }
}
