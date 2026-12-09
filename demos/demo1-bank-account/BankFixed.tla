---- MODULE BankFixed ----
\* The fix: CHECK and SUBTRACT in ONE atomic label. No actor can interleave between the check and
\* the withdrawal, so the balance never drops below zero. TLC finds no counterexample.
EXTENDS Integers
CONSTANT NumActors

(*--algorithm bank
variable acc = 5;

process actor \in 1..NumActors
variable amount \in 1..5;
begin
  CheckAndWithdraw:                 \* one label: check and subtract are a single atomic step
    if acc >= amount then
      acc := acc - amount;
    end if;
end process;
end algorithm; *)
\* BEGIN TRANSLATION (chksum(pcal) = "e78a1356" /\ chksum(tla) = "51abdfe3")
VARIABLES acc, pc, amount

vars == << acc, pc, amount >>

ProcSet == (1..NumActors)

Init == (* Global variables *)
        /\ acc = 5
        (* Process actor *)
        /\ amount \in [1..NumActors -> 1..5]
        /\ pc = [self \in ProcSet |-> "CheckAndWithdraw"]

CheckAndWithdraw(self) == /\ pc[self] = "CheckAndWithdraw"
                          /\ IF acc >= amount[self]
                                THEN /\ acc' = acc - amount[self]
                                ELSE /\ TRUE
                                     /\ acc' = acc
                          /\ pc' = [pc EXCEPT ![self] = "Done"]
                          /\ UNCHANGED amount

actor(self) == CheckAndWithdraw(self)

(* Allow infinite stuttering to prevent deadlock on termination. *)
Terminating == /\ \A self \in ProcSet: pc[self] = "Done"
               /\ UNCHANGED vars

Next == (\E self \in 1..NumActors: actor(self))
           \/ Terminating

Spec == Init /\ [][Next]_vars

Termination == <>(\A self \in ProcSet: pc[self] = "Done")

\* END TRANSLATION 

NoOverdraft == acc >= 0
====
