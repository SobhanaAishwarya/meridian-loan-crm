@IsTest
private class EmiCalculatorTest {

    @IsTest
    static void calculatesStandardEmi() {
        // 5,00,000 at 11% for 36 months = 16,369.36 (reducing balance)
        Decimal emi = EmiCalculator.calculateEmi(500000, 11, 36);
        Assert.areEqual(16369.36, emi, 'EMI should match the bank formula');
    }

    @IsTest
    static void zeroRateSplitsPrincipalEvenly() {
        Assert.areEqual(10000, EmiCalculator.calculateEmi(120000, 0, 12));
    }

    @IsTest
    static void invalidInputsReturnZero() {
        Assert.areEqual(0, EmiCalculator.calculateEmi(null, 11, 12));
        Assert.areEqual(0, EmiCalculator.calculateEmi(100000, 11, 0));
        Assert.areEqual(0, EmiCalculator.calculateEmi(-5, 11, 12));
    }

    @IsTest
    static void ratioHandlesMissingIncome() {
        Assert.areEqual(25.00, EmiCalculator.emiToIncomePercent(25000, 100000));
        Assert.isNull(EmiCalculator.emiToIncomePercent(25000, 0));
        Assert.isNull(EmiCalculator.emiToIncomePercent(null, 100000));
    }
}
