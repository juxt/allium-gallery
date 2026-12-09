-- Excerpt from IBM/Bank-of-Z src/base/cics/cobol/BNK1CRA.cbl (the money-input path).
-- The amount is parsed into a COMP-2 double then MOVEd into S9(10)V99 (no ROUNDED).

   70         01 AMTI9                        PIC 9(12).
   71  
   72         01 WS-AMOUNT-AS-FLOAT COMP-2.
   73         01 WS-NUM-COUNT-TOTAL           PIC S9(8) BINARY.
   74         01 WS-NUM-COUNT-POINT           PIC S9(8) BINARY.
       ...
  489             MOVE 0 TO SUBPGM-AMT.
  490  
  491        *
  492        *    Provide the correct Amount
  493        *
  494             IF SIGNI = '-'
  495                COMPUTE WS-AMOUNT-AS-FLOAT = WS-AMOUNT-AS-FLOAT * -1
  496             END-IF.
  497  
  498             MOVE WS-AMOUNT-AS-FLOAT TO SUBPGM-AMT.
  499  
       ...
 1131             END-IF.
 1132  
 1133             COMPUTE WS-AMOUNT-AS-FLOAT =
 1134                FUNCTION NUMVAL(WS-AMOUNT-UNSTR(1:WS-AMOUNT-UNSTR-L)).
 1135  
       ...
