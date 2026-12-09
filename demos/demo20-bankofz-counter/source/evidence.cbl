-- Evidence for demo20: account-number allocation is an ENQ-guarded read-increment-write
-- of a DB2 CONTROL row (named 'Named Counter' in the comments, but actually a hand-rolled
-- counter + an application ENQ lock). Excerpts from the real IBM/Bank-of-Z source, CREACC.cbl.

== ENQ the per-sort-code counter name (the lock) ==
  437             EXEC CICS ENQ
  438                  RESOURCE(NCS-ACC-NO-NAME)
  439                  LENGTH(16)
  440                  RESP(WS-CICS-RESP)
  441                  RESP2(WS-CICS-RESP2)
  442                  END-EXEC.

== read the CONTROL value, add 1, write it back (inside the lock) ==
  487             STRING REQUIRED-SORT-CODE DELIMITED BY SIZE
  488                    '-' DELIMITED BY SIZE
  489                    'ACCOUNT-LAST' DELIMITED BY SIZE
  490                INTO HV-CONTROL-NAME
  491  
  492             DISPLAY 'CREACC: Selecting CONTROL for name='
  493                     HV-CONTROL-NAME
  494  
  495             EXEC SQL
  496                SELECT CONTROL_NAME,
  497                         CONTROL_VALUE_NUM,
  498                         CONTROL_VALUE_STR
  499                INTO :HV-CONTROL-NAME,
  500                        :HV-CONTROL-VALUE-NUM,
  501                        :HV-CONTROL-VALUE-STR
  502                FROM CONTROL
  503                WHERE CONTROL_NAME = :HV-CONTROL-NAME
  504             END-EXEC.
        ...
  580                DISPLAY 'CREACC: SELECT successful, current value='
  581                        HV-CONTROL-VALUE-NUM
  582                ADD 1 TO HV-CONTROL-VALUE-NUM GIVING
  583                   COMM-NUMBER
  584                   ACCOUNT-NUMBER
  585                   REQUIRED-ACCT-NUMBER3
  586                   NCS-ACC-NO-VALUE
  587                   HV-CONTROL-VALUE-NUM
  588  
  589                DISPLAY 'CREACC: New account number will be='
  590                        ACCOUNT-NUMBER
  591                DISPLAY 'CREACC: Updating CONTROL table'
  592  
  593               EXEC SQL
  594                 UPDATE CONTROL
  595                 SET CONTROL_VALUE_NUM = :HV-CONTROL-VALUE-NUM
  596                 WHERE (CONTROL_NAME = :HV-CONTROL-NAME)
  597               END-EXEC

== DEQ only after the ACCOUNT and PROCTRAN rows are written (lock held across the write) ==
  973             PERFORM WRITE-PROCTRAN.
  974  
  975             PERFORM DEQ-NAMED-COUNTER.
  976  
  977        *
