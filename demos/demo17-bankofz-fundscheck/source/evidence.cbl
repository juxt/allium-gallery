-- Evidence for demo17: the overdraft floor exists on ONE of four money paths.
-- Excerpts from the real IBM/Bank-of-Z CICS COBOL source.

== DBCRFUN.cbl: the funds check, GATED on COMM-FACILTYPE = 496 (the payment path) ==
  340                MOVE 0 TO WS-DIFFERENCE
  341                COMPUTE WS-DIFFERENCE = HV-ACCOUNT-AVAIL-BAL
  342                   + COMM-AMT
  343  
  344                IF WS-DIFFERENCE < 0 AND COMM-FACILTYPE = 496
  345        D          DISPLAY 'insufficient funds!'
  346                   MOVE 'N' TO COMM-SUCCESS
  347                   MOVE '3' TO COMM-FAIL-CODE
  348  
  349                   GO TO UAD999
  350                END-IF

== XFRFUN.cbl: the transfer FROM-leg debit -- unconditional, no funds check ==
  984        *    the FROM account.
  985        *
  986             COMPUTE HV-ACCOUNT-AVAIL-BAL =
  987             HV-ACCOUNT-AVAIL-BAL - COMM-AMT.
  988  
  989             COMPUTE HV-ACCOUNT-ACTUAL-BAL =
  990             HV-ACCOUNT-ACTUAL-BAL - COMM-AMT.

== IBTRAN.cbl (IMS): the withdrawal -- unconditional, no funds check ==
  338        * UPDATE THE BALANCE AND LASTTXID IN THE ACCOUNT SEGMENT FIRST
  339                 COMPUTE LASTTXID-ACC = LASTTXID-ACC + 1
  340                 IF IN-TRXTYPE = 'w' OR IN-TRXTYPE = 'W'
  341                   COMPUTE BALANCE-ACC = BALANCE-ACC - AMOUNT-HIST
  342                 ELSE
  343                   COMPUTE BALANCE-ACC = BALANCE-ACC + AMOUNT-HIST
  344                 END-IF
  345                 DISPLAY 'ACCT-ACT: NEWBAL=' BALANCE-ACC
