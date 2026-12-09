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
package org.apache.fineract.portfolio.loanproduct.domain;

import static org.junit.jupiter.api.Assertions.assertThrows;

import java.util.ArrayList;
import java.util.EnumSet;
import java.util.List;
import java.util.stream.Collectors;
import org.apache.commons.lang3.tuple.Pair;
import org.apache.fineract.infrastructure.core.exception.PlatformApiDataValidationException;
import org.junit.jupiter.api.Test;

/**
 * Allium demo F-A1 — the advanced-payment-allocation completeness check is null-blind and is not a total cover.
 *
 * The product API parser maps an unrecognised allocation-rule name to {@code null}
 * (AdvancedPaymentAllocationsJsonParser: {@code Enums.getIfPresent(...).orNull()}). The only completeness gate,
 * {@link AdvancedPaymentAllocationsValidator#validatePairOfOrderAndPaymentAllocationType}, checks count==12,
 * distinctness, and orders 1..12 — and {@code null} counts as a distinct value. So an incomplete, null-bearing
 * rule set (11 real types + one null from a one-character typo) passes every check the validator's own error
 * messages advertise ("exactly 12", "no duplicates"), is persisted, and NPEs at transaction time where the
 * processor does {@code groupingBy(PaymentAllocationType::getDueType)}.
 *
 * These two tests are a bug demonstration, not a regression guard:
 *  - validatorShouldRejectNullBearingAllocationSet FAILS (red) — it asserts the behaviour the validator should
 *    have (reject the incomplete set) and the validator does not, so red == the bug is present.
 *  - acceptedSetNpesAtGroupingByDueType PASSES — it documents the downstream NPE the accepted set causes.
 */
class AlliumAllocationCoverGapTest {

    private final AdvancedPaymentAllocationsValidator underTest = new AdvancedPaymentAllocationsValidator();

    /** A 12-entry list, orders 1..12, with ONE allocation type replaced by null (the dropped DUE_PRINCIPAL). */
    private static List<Pair<Integer, PaymentAllocationType>> twelveEntriesWithOneNullType() {
        List<PaymentAllocationType> types = new ArrayList<>(EnumSet.allOf(PaymentAllocationType.class).stream().toList());
        types.set(0, null); // what the parser produces for a misspelled rule name, e.g. "DUE_PRINCIPLE"
        List<Pair<Integer, PaymentAllocationType>> pairs = new ArrayList<>();
        for (int i = 0; i < types.size(); i++) {
            pairs.add(Pair.of(i + 1, types.get(i)));
        }
        return pairs;
    }

    @Test
    void validatorShouldRejectNullBearingAllocationSet() {
        // The validator advertises a completeness guarantee ("exactly 12", "no duplicates"). A null-bearing,
        // incomplete set should therefore be rejected. It is NOT: null passes as a distinct value, and there is
        // no total-cover / non-null check. This assertion fails -> the bug is confirmed present on the real code.
        assertThrows(PlatformApiDataValidationException.class,
                () -> underTest.validatePairOfOrderAndPaymentAllocationType(twelveEntriesWithOneNullType()));
    }

    @Test
    void acceptedSetNpesAtGroupingByDueType() {
        // The accepted (null-bearing) set is what the processor later groups by due type
        // (AdvancedPaymentScheduleTransactionProcessor: groupingBy(PaymentAllocationType::getDueType)).
        List<PaymentAllocationType> types = new ArrayList<>(EnumSet.allOf(PaymentAllocationType.class).stream().toList());
        types.set(0, null);
        assertThrows(NullPointerException.class,
                () -> types.stream().collect(Collectors.groupingBy(PaymentAllocationType::getDueType)));
    }
}
