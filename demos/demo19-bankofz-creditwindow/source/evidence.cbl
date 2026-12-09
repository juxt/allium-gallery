-- Evidence for demo19: credit score = mean of agencies answering within a 3s window.
-- Excerpts from the real IBM/Bank-of-Z CICS COBOL source.

== CRECUST.cbl: the single 3-second window, then drain only completed children ==
  731        *    and then FETCH any data
  732        *
  733             EXEC CICS DELAY
  734                  FOR SECONDS(3)
  735                  END-EXEC.
  736  
  737             MOVE 'N' TO WS-FINISHED-FETCHING.
  738             MOVE 0 TO WS-RETRIEVED-CNT.
  739             MOVE 0 TO WS-TOTAL-CS-SCR.
  740  
  741             PERFORM UNTIL WS-FINISHED-FETCHING = 'Y'
  742  
  743                     MOVE SPACES TO WS-ANY-CHILD-FETCH-ABCODE
  744  
  745        *
  746        *       Fetch an available reply immediately (without
  747        *       waiting).
  748        *
  749                     EXEC CICS FETCH ANY(WS-ANY-CHILD-FETCH-TKN)
  750                          CHANNEL(WS-ANY-CHILD-FETCH-CHAN)
  751                          NOSUSPEND
  752                          COMPSTATUS(WS-CHILD-FETCH-COMPST)
  753                          ABCODE(WS-ANY-CHILD-FETCH-ABCODE)
  754                          RESP(WS-CICS-RESP)
  755                          RESP2(WS-CICS-RESP2)
  756                          END-EXEC

== CRECUST.cbl: score = sum / responder-count (integer truncation, divisor is the count) ==
  810        *                credit agencies that responded
  811        *
  812                              COMPUTE WS-ACTUAL-CS-SCR = WS-TOTAL-CS-SCR /
  813                                 WS-RETRIEVED-CNT
  814                              MOVE WS-ACTUAL-CS-SCR TO COMM-CREDIT-SCORE

== CRECUST.cbl: zero responders aborts customer creation ==
  773        *
  774                           IF WS-RETRIEVED-CNT = 0
  775                              MOVE 'Y' TO WS-FINISHED-FETCHING
  776                              MOVE 0 TO COMM-CREDIT-SCORE
  777                              MOVE 'Y' TO WS-CREDIT-CHECK-ERROR

== CRDTAGY1.cbl: each agency delays a random 1-3s, returns a random score 1-999 ==
  108             MOVE EIBTASKN           TO WS-SEED.
  109  
  110             COMPUTE WS-DELAY-AMT = ((3 - 1)
  111                              * FUNCTION RANDOM(WS-SEED)) + 1.
  112  
  113             EXEC CICS DELAY
  114                  FOR SECONDS(WS-DELAY-AMT)
  115                  RESP(WS-CICS-RESP)
  116                  RESP2(WS-CICS-RESP2)
  117             END-EXEC.
  199        *
  200  
  201             COMPUTE WS-NEW-CREDSCORE = ((999 - 1)
  202                              * FUNCTION RANDOM) + 1.
  203  
  204             MOVE WS-NEW-CREDSCORE TO CUSTOMER-CREDIT-SCORE
