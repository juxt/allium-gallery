/**
 * Licensed to the Apache Software Foundation (ASF) under one
 * or more contributor license agreements. See the NOTICE file
 * distributed with this work for additional information
 * regarding copyright ownership. The ASF licenses this file
 * to you under the Apache License, Version 2.0 (the
 * "License"); you may not use this file except in compliance
 * with the License. You may obtain a copy of the License at
 *
 * http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing,
 * software distributed under the License is distributed on an
 * "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY
 * KIND, either express or implied. See the License for the
 * specific language governing permissions and limitations
 * under the License.
 */
package org.apache.fineract.portfolio.loanaccount.domain.transactionprocessor.impl;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.mockito.Mockito.mock;

import java.io.IOException;
import java.math.BigDecimal;
import java.math.MathContext;
import java.math.RoundingMode;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.LocalDate;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import org.apache.fineract.infrastructure.businessdate.domain.BusinessDateType;
import org.apache.fineract.infrastructure.core.domain.ActionContext;
import org.apache.fineract.infrastructure.core.domain.ExternalId;
import org.apache.fineract.infrastructure.core.domain.FineractPlatformTenant;
import org.apache.fineract.infrastructure.core.service.ExternalIdFactory;
import org.apache.fineract.infrastructure.core.service.ThreadLocalContextUtil;
import org.apache.fineract.organisation.monetary.domain.MonetaryCurrency;
import org.apache.fineract.organisation.monetary.domain.Money;
import org.apache.fineract.organisation.monetary.domain.MoneyHelper;
import org.apache.fineract.organisation.office.domain.Office;
import org.apache.fineract.portfolio.loanaccount.domain.Loan;
import org.apache.fineract.portfolio.loanaccount.domain.LoanRepaymentScheduleInstallment;
import org.apache.fineract.portfolio.loanaccount.domain.LoanTransaction;
import org.apache.fineract.portfolio.loanaccount.serialization.LoanChargeValidator;
import org.apache.fineract.portfolio.loanaccount.service.LoanBalanceService;
import org.apache.fineract.portfolio.loanaccount.domain.transactionprocessor.MoneyHolder;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.MockedStatic;
import org.mockito.Mockito;

/**
 * Allium demo F-A2 — the overpayment holder seed decides whether a chargeback absorbs a customer's credit or
 * creates new debt. Calls the REAL {@code processCreditTransaction} (the credit split at
 * AbstractLoanRepaymentScheduleTransactionProcessor:518) on an actual FineractStyle processor, with the two
 * seeds the two code paths use: the LIVE path seeds the holder from the loan's true overpaid balance (300
 * here), the REPLAY path seeds it to zero (:172) and a fully-consumed repayment clobbers it to zero (:254-255).
 *
 * The values asserted and written to the trace are produced by the real method, not a model.
 *  - replaySeedZero_createsNewPrincipal FAILS (red): with holder 0, a 300 chargeback that should be absorbed by
 *    300 of existing credit instead creates 300 of NEW principal. Red == the bug is present on the real code.
 *  - liveSeedTrueBalance_absorbsCredit passes: with holder 300, it creates 0 new principal.
 * It also writes a trace (the real split values) for `allium monitor spec/replay-conservation.allium`.
 */
public class AlliumReplayOverpaymentTest {

    private static final MonetaryCurrency CCY = new MonetaryCurrency("USD", 2, 1);
    private static final MockedStatic<MoneyHelper> MONEY_HELPER = Mockito.mockStatic(MoneyHelper.class);
    private final LocalDate txnDate = LocalDate.of(2023, 7, 11);
    private final LocalDate dueDate = LocalDate.of(2023, 7, 31); // after txnDate -> the credit maps cleanly
    private final Money zero = Money.zero(CCY);
    private final Money threeHundred = Money.of(CCY, BigDecimal.valueOf(300));

    /** Exposes the protected credit-split method of the real processor (a subclass may access it). */
    static final class Probe extends FineractStyleLoanRepaymentScheduleTransactionProcessor {
        Probe(ExternalIdFactory f, LoanChargeValidator v, LoanBalanceService b) {
            super(f, v, b);
        }

        void split(LoanTransaction t, MoneyHolder h, MonetaryCurrency c, List<LoanRepaymentScheduleInstallment> i) {
            processCreditTransaction(t, h, c, i);
        }
    }

    private Probe underTest;
    private Office office;
    private Loan loan;

    @BeforeAll
    public static void init() {
        MONEY_HELPER.when(MoneyHelper::getMathContext).thenReturn(new MathContext(12, RoundingMode.HALF_EVEN));
        MONEY_HELPER.when(MoneyHelper::getRoundingMode).thenReturn(RoundingMode.HALF_EVEN);
    }

    @AfterAll
    public static void destruct() {
        MONEY_HELPER.close();
    }

    @BeforeEach
    public void setUp() {
        underTest = new Probe(mock(ExternalIdFactory.class), mock(LoanChargeValidator.class), mock(LoanBalanceService.class));
        office = mock(Office.class);
        loan = mock(Loan.class);
        ThreadLocalContextUtil.setTenant(new FineractPlatformTenant(1L, "default", "Default", "Asia/Kolkata", null));
        ThreadLocalContextUtil.setActionContext(ActionContext.DEFAULT);
        ThreadLocalContextUtil.setBusinessDates(new HashMap<>(Map.of(BusinessDateType.BUSINESS_DATE, txnDate)));
    }

    @AfterEach
    public void tearDown() {
        ThreadLocalContextUtil.reset();
    }

    private LoanTransaction chargebackOf300() {
        // processCreditTransaction's split (lines 517-522) reads only amount + holder; type is not inspected.
        return Mockito.spy(LoanTransaction.repayment(office, threeHundred, null, txnDate, ExternalId.empty()));
    }

    private LoanRepaymentScheduleInstallment futureInstallment() {
        return Mockito.spy(new LoanRepaymentScheduleInstallment(loan, 1, LocalDate.of(2023, 6, 11), dueDate,
                BigDecimal.valueOf(500L), BigDecimal.ZERO, BigDecimal.ZERO, BigDecimal.ZERO, false, null, BigDecimal.ZERO));
    }

    /** The money each seed allocates to NEW principal, from the real method. */
    private BigDecimal principalCreatedWithHolder(Money seed) {
        LoanTransaction cb = chargebackOf300();
        underTest.split(cb, new MoneyHolder(seed), CCY, List.of(futureInstallment()));
        return cb.getPrincipalPortion(CCY).getAmount();
    }

    @Test
    public void liveSeedTrueBalance_absorbsCredit() {
        // LIVE: holder seeded from the loan's true overpaid balance (300). The chargeback is absorbed.
        assertEquals(0, principalCreatedWithHolder(threeHundred).compareTo(BigDecimal.ZERO),
                "live path: 300 credit should absorb the 300 chargeback, creating no new principal");
    }

    @Test
    public void replaySeedZero_createsNewPrincipal() {
        // REPLAY: holder seeded 0 (:172) / clobbered to 0 (:254-255). The SAME chargeback now creates new debt.
        // Asserts the correct behaviour (no new principal) -> FAILS on the real code -> the bug is confirmed.
        assertEquals(0, principalCreatedWithHolder(zero).compareTo(BigDecimal.ZERO),
                "replay path: 300 credit is available, so the chargeback must create NO new principal");
    }

    @Test
    public void emitRealTraces() throws IOException {
        // Capture the REAL split values (not a model) into traces for `allium monitor`.
        BigDecimal live = principalCreatedWithHolder(threeHundred);   // live/patched seed = true overpaid balance
        BigDecimal replay = principalCreatedWithHolder(zero);         // replay seed = zero (:172 / :254-255 clobber)
        String tmp = System.getProperty("java.io.tmpdir");
        Path replayOut = Path.of(tmp, "demo22-replay-real.trace");
        Path liveOut = Path.of(tmp, "demo22-live-real.trace");
        String header = "# captured from the real AbstractLoanRepaymentScheduleTransactionProcessor.processCreditTransaction\n";
        Files.writeString(replayOut, header
                + "period=0 amount=300 is_chargeback=true overpaid_before=300 principal_created=" + replay.toPlainString() + "\n");
        Files.writeString(liveOut, header
                + "period=0 amount=300 is_chargeback=true overpaid_before=300 principal_created=" + live.toPlainString() + "\n");
        System.out.println("ALLIUM real traces written to:\n  " + replayOut + "\n  " + liveOut);
        System.out.println("ALLIUM real principal_created: live(seed=300)=" + live.toPlainString()
                + "  replay(seed=0)=" + replay.toPlainString());
    }
}
