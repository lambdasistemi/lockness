import Lockness.Counterexamples.LineageRefutation

namespace Lockness.Sim
open Counterexamples Counterexamples.AppExamples Counterexamples.LineageExamples

private def expectWalk (label : String) (actual expected : Except Refusal (List Bytes)) :
    IO Bool := do
  if decide (actual = expected) then return true
  IO.eprintln s!"unexpected lineage outcome: {label} {reprStr actual}; expected {reprStr expected}"
  return false

private def refusedAt : Except Refusal (List Bytes) := .error (.evidenceFailure selected)

-- The expected outcome of every journey comes from the fixture's honest chain or from the
-- refusal rule; never from the walk.
private def honestWalk (archive : Archive) (fuel : Nat) (from' : OutRef := start) :
    Except Refusal (List Bytes) := walkLineage scheme archive fuel selected from'

def lineageScenario (scenario : String) : IO UInt32 := do
  match scenario with
  | "complete" =>
    unless ← expectWalk scenario (honestWalk honestArchive 5) (.ok expectedIds) do return 1
    unless ← expectWalk "complete with spare fuel" (honestWalk honestArchive 100) (.ok expectedIds) do
      return 1
    -- The honest chain has more than one relevant transaction, and transactions that are not.
    unless decide (expectedIds.length > 1 ∧ expectedIds.Nodup ∧
        idOf 3 ∉ expectedIds ∧ idOf 5 ∉ expectedIds ∧ idOf 0 ∉ expectedIds ∧
        expectedIds.getLast? = some (idOf 1)) do
      IO.eprintln "unexpected lineage outcome: the fixture does not describe a chain with a mint and irrelevant transactions"
      return 1
    IO.println s!"complete ids={reprStr expectedIds}: the {expectedIds.length} transactions whose effective outputs carry the token, newest first, ending at the mint {reprStr (idOf 1)}; the irrelevant {reprStr (idOf 3)}, the funding {reprStr (idOf 0)} and the invalid {reprStr (idOf 5)} whose ordinary output never exists are absent"
    return 0
  | "substituted-body" =>
    -- The provider serves a forged mint under the second transfer's id.
    unless ← expectWalk scenario (honestWalk substitutedArchive 5) refusedAt do return 1
    unless ← expectWalk "the same chain without the substitution" (honestWalk honestArchive 5)
        (.ok expectedIds) do return 1
    unless ← expectWalk "substituted body without the body hash check"
        (walkUnhashed scheme substitutedArchive 5 selected start)
        (.ok [idOf 6, idOf 10, idOf 4]) do return 1
    unless decide (scheme.txHash [9] ≠ idOf 4 ∧ idOf 1 ∈ expectedIds ∧
        idOf 1 ∉ [idOf 6, idOf 10, idOf 4]) do
      return 1
    IO.println s!"substituted-body served bytes {reprStr ([9] : Bytes)} hash to {reprStr (scheme.txHash [9])}, not {reprStr (idOf 4)}: refused; without the body hash check the walk accepts {reprStr [idOf 6, idOf 10, idOf 4]} and misses the relevant {reprStr (idOf 2)} and mint {reprStr (idOf 1)}"
    return 0
  | "stop-on-claim" =>
    unless ← expectWalk scenario (honestWalk honestArchive 5) (.ok expectedIds) do return 1
    unless ← expectWalk "stop on the provider's claim"
        (walkStoppingAt claimedId scheme honestArchive 5 selected start)
        (.ok [idOf 6, idOf 10, idOf 4, claimedId]) do return 1
    unless decide (idOf 1 ∈ expectedIds ∧ idOf 1 ∉ [idOf 6, idOf 10, idOf 4, claimedId]) do return 1
    IO.println s!"stop-on-claim the provider says the history is complete at {reprStr claimedId}: the walk stops at the mint and returns {reprStr expectedIds}; stopping on the claim returns {reprStr [idOf 6, idOf 10, idOf 4, claimedId]} and misses the mint {reprStr (idOf 1)}"
    return 0
  | "invalid-flag" =>
    -- The same body, hash and chain; only the served flag differs.
    unless ← expectWalk scenario (honestWalk invalidFlagArchive 5) refusedAt do return 1
    unless ← expectWalk "the same archive with the flag valid" (honestWalk honestArchive 5)
        (.ok expectedIds) do return 1
    unless decide (invalidFlagArchive (idOf 4) = some ⟨[4], false⟩ ∧
        honestArchive (idOf 4) = some ⟨[4], true⟩) do return 1
    IO.println s!"invalid-flag the provider serves the second transfer {reprStr (idOf 4)} with the flag invalid, whose collateral input names a forged mint: refused at the selected point; with the flag valid the same body is accepted and followed through its transfer input"
    return 0
  | "two-carrying-inputs" =>
    unless ← expectWalk scenario (honestWalk extendedArchive 5 twoCarryingStart) refusedAt do return 1
    unless ← expectWalk "no carrying input" (honestWalk extendedArchive 5 noCarryingStart) refusedAt do
      return 1
    -- A body with two inputs of which one carries is not the case: the walk follows that one.
    unless ← expectWalk "two inputs, one carrying" (honestWalk extendedArchive 5 (ref 4 0))
        (.ok [idOf 4, idOf 2, idOf 1]) do return 1
    IO.println s!"two-carrying-inputs a body spending two carrying outputs and a body spending none are refused; the second transfer, with two inputs of which one carries, is followed"
    return 0
  | "exhausted-fuel" =>
    unless ← expectWalk "fuel 4" (honestWalk honestArchive 4) refusedAt do return 1
    unless ← expectWalk "fuel 0" (honestWalk honestArchive 0) refusedAt do return 1
    unless ← expectWalk "fuel 5" (honestWalk honestArchive 5) (.ok expectedIds) do return 1
    IO.println s!"exhausted-fuel the chain has {expectedIds.length} links: fuel {expectedIds.length - 1} is refused with no prefix accepted, fuel {expectedIds.length} accepts the whole history"
    return 0
  | "collateral-return" =>
    -- The token moves through an invalid transaction's collateral return: the walk follows its
    -- collateral inputs, and the transaction is part of the history.
    unless ← expectWalk scenario (honestWalk honestArchive 5) (.ok expectedIds) do return 1
    unless ← expectWalk "from the collateral return itself" (honestWalk honestArchive 5 collateralStart)
        (.ok [idOf 10, idOf 4, idOf 2, idOf 1]) do return 1
    unless decide (idOf 10 ∈ expectedIds ∧ honest.contains ([10], false) ∧
        collateralBody.effectiveInputs false = [ref 4 0] ∧ collateralBody.inputs = [ref 9 0] ∧
        idOf 9 ∉ expectedIds) do
      IO.eprintln "unexpected lineage outcome: the fixture's invalid transaction is not a collateral move"
      return 1
    IO.println s!"collateral-return the invalid transaction {reprStr (idOf 10)} spends {reprStr (ref 4 0)} as collateral and creates the token at index {collateralBody.outputs.length} of its collateral return: accepted, ids={reprStr expectedIds}; its ordinary input {reprStr (ref 9 0)} is not followed"
    return 0
  | "flag-disagrees" =>
    -- The index selects the branch; a served flag that says otherwise is refused, both ways.
    unless ← expectWalk scenario (honestWalk flagTrueArchive 5) refusedAt do return 1
    unless ← expectWalk "a valid transaction served as invalid" (honestWalk invalidFlagArchive 5)
        refusedAt do return 1
    unless ← expectWalk "the same chain with honest flags" (honestWalk honestArchive 5)
        (.ok expectedIds) do return 1
    IO.println s!"flag-disagrees the collateral return {reprStr (ref 10 1)} served with the flag valid, and the output {reprStr (ref 4 0)} served with the flag invalid: both refused at the selected point; honest flags are accepted"
    return 0
  | "index-out-of-range" =>
    unless ← expectWalk scenario (honestWalk honestArchive 5 (ref 10 2)) refusedAt do return 1
    unless ← expectWalk "past the outputs of a valid transaction" (honestWalk honestArchive 5 (ref 6 5))
        refusedAt do return 1
    unless ← expectWalk "the slot of a collateral return on a valid transaction"
        (honestWalk honestArchive 5 (ref 4 2)) refusedAt do return 1
    IO.println s!"index-out-of-range {reprStr (ref 10 2)} is past the collateral return, {reprStr (ref 6 5)} past the outputs, {reprStr (ref 4 2)} names a collateral return a valid transaction does not have: each refused at the selected point"
    return 0
  | _ =>
    IO.eprintln "unknown lineage scenario; choose complete, substituted-body, stop-on-claim, invalid-flag, two-carrying-inputs, exhausted-fuel, collateral-return, flag-disagrees or index-out-of-range"
    return 64

end Lockness.Sim
