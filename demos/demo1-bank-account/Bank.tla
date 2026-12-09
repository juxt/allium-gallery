---- MODULE Bank ----
\* Hillel Wayne's "no overdrafts" example (learntla.com): the canonical TLA+ 101 concurrency bug.
\* Each actor CHECKS the balance, then in a SEPARATE step SUBTRACTS. The label boundary between
\* Check and Withdraw is the interleaving point: two actors can both pass their check on the same
\* balance and both subtract, driving it below zero.
EXTENDS Integers
CONSTANT NumActors

(*--algorithm bank
variable acc = 5;

process actor \in 1..NumActors
variable amount \in 1..5;
begin
  Check:
    if acc >= amount then
  Withdraw:                       \* a separate label: another actor may run between Check and Withdraw
      acc := acc - amount;
    end if;
end process;
end algorithm; *)
\* BEGIN TRANSLATION (chksum(pcal) = "cd37d8b2" /\ chksum(tla) = "68b8f74a")
VARIABLES acc, pc, amount

vars == << acc, pc, amount >>

ProcSet == (1..NumActors)

Init == (* Global variables *)
        /\ acc = 5
        (* Process actor *)
        /\ amount \in [1..NumActors -> 1..5]
        /\ pc = [self \in ProcSet |-> "Check"]

Check(self) == /\ pc[self] = "Check"
               /\ IF acc >= amount[self]
                     THEN /\ pc' = [pc EXCEPT ![self] = "Withdraw"]
                     ELSE /\ pc' = [pc EXCEPT ![self] = "Done"]
               /\ UNCHANGED << acc, amount >>

Withdraw(self) == /\ pc[self] = "Withdraw"
                  /\ acc' = acc - amount[self]
                  /\ pc' = [pc EXCEPT ![self] = "Done"]
                  /\ UNCHANGED amount

actor(self) == Check(self) \/ Withdraw(self)

(* Allow infinite stuttering to prevent deadlock on termination. *)
Terminating == /\ \A self \in ProcSet: pc[self] = "Done"
               /\ UNCHANGED vars

Next == (\E self \in 1..NumActors: actor(self))
           \/ Terminating

Spec == Init /\ [][Next]_vars

Termination == <>(\A self \in ProcSet: pc[self] = "Done")

\* END TRANSLATION 

NoOverdraft == acc >= 0           \* the safety invariant TLC checks in every reachable state
====
