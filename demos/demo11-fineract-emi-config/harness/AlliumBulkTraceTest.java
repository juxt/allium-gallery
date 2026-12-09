/**
 * Bulk trace generator for the Allium demo11. Drives the REAL ProgressiveEMICalculator over many
 * loans and writes ONE large trace (one row per repayment period across all loans). The day-count
 * convention is read from the system property `allium.diy` (DAYS_360 or DAYS_365), so the SAME real
 * calculator can be run under a correct config and a changed config, and the traces compared.
 * Output path from `allium.trace.out`. stubOnly mocks avoid the Mockito memory artefact.
 */
package org.apache.fineract.portfolio.loanproduct.calc;

import java.io.IOException;
import java.math.BigDecimal;
import java.math.MathContext;
import java.math.RoundingMode;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;
import org.apache.fineract.infrastructure.core.service.ThreadLocalContextUtil;
import org.apache.fineract.organisation.monetary.data.CurrencyData;
import org.apache.fineract.organisation.monetary.domain.Money;
import org.apache.fineract.organisation.monetary.domain.MoneyHelper;
import org.apache.fineract.portfolio.common.domain.DaysInMonthType;
import org.apache.fineract.portfolio.common.domain.DaysInYearType;
import org.apache.fineract.portfolio.common.domain.PeriodFrequencyType;
import org.apache.fineract.portfolio.loanaccount.loanschedule.domain.DefaultScheduledDateGenerator;
import org.apache.fineract.portfolio.loanaccount.loanschedule.domain.LoanScheduleModelRepaymentPeriod;
import org.apache.fineract.portfolio.loanproduct.calc.data.ProgressiveLoanInterestScheduleModel;
import org.apache.fineract.portfolio.loanproduct.calc.data.RepaymentPeriod;
import org.apache.fineract.portfolio.loanproduct.domain.ILoanConfigurationDetails;
import org.apache.fineract.portfolio.loanproduct.domain.InterestCalculationPeriodMethod;
import org.apache.fineract.portfolio.loanproduct.domain.InterestMethod;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;
import org.mockito.MockedStatic;
import org.mockito.Mockito;

class AlliumBulkTraceTest {

    private static final ProgressiveEMICalculator emiCalculator = new ProgressiveEMICalculator(new DefaultScheduledDateGenerator());
    private static MockedStatic<ThreadLocalContextUtil> tlc;
    private static MockedStatic<MoneyHelper> mh;
    private static final MathContext mc = new MathContext(12, RoundingMode.HALF_EVEN);
    private static final CurrencyData ccy = new CurrencyData("USD", "USD", 2, 1, "$", "USD");

    private static final double[] PRINCIPALS = { 5000, 12000, 25000, 60000, 120000, 250000 };
    private static final double[] RATES = { 3.5, 5.0, 6.9, 9.9, 12.5 };
    private static final int[] TERMS = { 12, 24, 36 };

    @BeforeAll
    public static void init() {
        tlc = Mockito.mockStatic(ThreadLocalContextUtil.class);
        mh = Mockito.mockStatic(MoneyHelper.class);
        mh.when(MoneyHelper::getRoundingMode).thenReturn(RoundingMode.HALF_EVEN);
        mh.when(MoneyHelper::getMathContext).thenReturn(new MathContext(12, RoundingMode.HALF_EVEN));
    }

    @AfterAll
    public static void tearDown() { tlc.close(); mh.close(); }

    private static ILoanConfigurationDetails cfg(double annualRate, DaysInYearType diy) {
        ILoanConfigurationDetails c = Mockito.mock(ILoanConfigurationDetails.class, Mockito.withSettings().stubOnly());
        Mockito.when(c.isInterestRecognitionOnDisbursementDate()).thenReturn(false);
        Mockito.when(c.getDaysInYearCustomStrategy()).thenReturn(null);
        Mockito.when(c.getCurrencyData()).thenReturn(ccy);
        Mockito.when(c.getInterestMethod()).thenReturn(InterestMethod.DECLINING_BALANCE);
        Mockito.when(c.getInterestCalculationPeriodMethod()).thenReturn(InterestCalculationPeriodMethod.DAILY);
        Mockito.when(c.isAllowPartialPeriodInterestCalculation()).thenReturn(true);
        Mockito.when(c.getGraceOnPrincipalPayment()).thenReturn(0);
        Mockito.when(c.getGraceOnInterestPayment()).thenReturn(0);
        Mockito.when(c.getRepaymentPeriodFrequencyType()).thenReturn(PeriodFrequencyType.MONTHS);
        Mockito.when(c.getRepayEvery()).thenReturn(1);
        Mockito.when(c.isAllowFullTermForTranche()).thenReturn(false);
        Mockito.when(c.getAnnualNominalInterestRate()).thenReturn(BigDecimal.valueOf(annualRate));
        Mockito.when(c.getDaysInYearType()).thenReturn(diy.getValue());
        Mockito.when(c.getDaysInMonthType()).thenReturn(DaysInMonthType.DAYS_30.getValue());
        return c;
    }

    private static String s(Money m) { return m == null ? "0" : m.getAmount().toPlainString(); }

    @Test
    public void bulk() throws IOException {
        DaysInYearType diy = DaysInYearType.valueOf(System.getProperty("allium.diy", "DAYS_360"));
        Path out = Paths.get(System.getProperty("allium.trace.out", "/tmp/bulk_" + diy.name() + ".trace"));
        Files.createDirectories(out.getParent());
        StringBuilder sb = new StringBuilder();
        sb.append("# Real Apache Fineract ProgressiveEMICalculator output. Day-count convention = ")
          .append(diy.name()).append(".\n");
        sb.append("# One row per repayment period across many loans. Fields: emi, interest, principal,\n");
        sb.append("# outstanding_start (opening balance), annual_rate (%), is_last (1 on each loan's final period).\n");
        int period = 0, loans = 0;
        LocalDate start = LocalDate.of(2024, 1, 1);
        for (double principal : PRINCIPALS) {
            for (double rate : RATES) {
                for (int term : TERMS) {
                    ILoanConfigurationDetails c = cfg(rate, diy);
                    List<LoanScheduleModelRepaymentPeriod> periods = new ArrayList<>();
                    for (int i = 0; i < term; i++) {
                        periods.add(LoanScheduleModelRepaymentPeriod.repayment(0, start.plusMonths(i), start.plusMonths(i + 1),
                                null, null, null, null, null, null, false, mc));
                    }
                    ProgressiveLoanInterestScheduleModel model =
                            emiCalculator.generatePeriodInterestScheduleModel(periods, c, null, mc);
                    emiCalculator.addDisbursement(model, start, Money.of(ccy, BigDecimal.valueOf(principal)));
                    List<RepaymentPeriod> rps = model.repaymentPeriods();
                    Money opening = Money.of(ccy, BigDecimal.valueOf(principal));
                    for (int i = 0; i < rps.size(); i++) {
                        RepaymentPeriod rp = rps.get(i);
                        sb.append("period=").append(period++)
                          .append(" emi=").append(s(rp.getEmi()))
                          .append(" interest=").append(s(rp.getDueInterest()))
                          .append(" principal=").append(s(rp.getDuePrincipal()))
                          .append(" outstanding_start=").append(s(opening))
                          .append(" annual_rate=").append(BigDecimal.valueOf(rate).toPlainString())
                          .append(" is_last=").append(i == rps.size() - 1 ? "1" : "0")
                          .append("\n");
                        opening = rp.getOutstandingLoanBalance();
                    }
                    loans++;
                }
            }
        }
        Files.writeString(out, sb.toString());
        System.out.println("ALLIUM_BULK diy=" + diy.name() + " loans=" + loans + " rows=" + period + " out=" + out);
    }
}
