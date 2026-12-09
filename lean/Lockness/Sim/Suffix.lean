import Lockness.Counterexamples.SuffixRefutation

namespace Lockness.Sim
open Counterexamples Counterexamples.AppExamples Counterexamples.VerdictExamples
open Counterexamples.HistoryExamples Counterexamples.SuffixExamples Counterexamples.LedgerExamples

private def expectClaim (label : String) (actual expected : Except Refusal HistoryClaim) :
    IO Bool := do
  if decide (actual = expected) then return true
  IO.eprintln s!"unexpected suffix outcome: {label} {reprStr actual}; expected {reprStr expected}"
  return false

private def expectTrue (label : String) (condition : Bool) : IO Bool := do
  if condition then return true
  IO.eprintln s!"unexpected suffix outcome: {label}"
  return false

private def refusedAt : Except Refusal HistoryClaim := .error (.evidenceFailure selected)

-- What the terminal accepts from a kept item and an offered suffix, on the first fixture.
private def lastFrom (kept : KeptItem) (answer : SuffixAnswer) : Except Refusal HistoryClaim :=
  acceptSuffix lastPolicy lastLinks publications selected verifiedProvider (suffixOffer answer) kept
private def countFrom (kept : KeptItem) (answer : SuffixAnswer) : Except Refusal HistoryClaim :=
  acceptSuffix countPolicy countLinks publications selected verifiedProvider (suffixOffer answer)
    kept

private def ids (items : List Reconstruction) : List Bytes := items.map treeId

private def transactionsOf (result : Except Refusal HistoryClaim) : List Reconstruction :=
  match result with
  | .ok claim => claim.result.transactions
  | .error _ => []

private def stateOf (result : Except Refusal HistoryClaim) : HistoryState :=
  match result with
  | .ok claim => claim.result.state
  | .error _ => []

private def afterRollback (kept : List KeptItem) (answer : SuffixAnswer) :
    Except Refusal HistoryClaim :=
  acceptAfterRollback lastPolicy lastLinks onSelectedChain publications selected verifiedProvider
    (suffixOffer answer) kept

def suffixScenario (scenario : String) : IO UInt32 := do
  -- The honest relevant history and its state, from the honest history and the semantics.
  let honestItems := (treeHistory lastPolicy.query selected).filter lastPolicy.relevant
  let honestState := (honestItems.getLast?.map treeId).getD lastPolicy.initial
  let honest : Except Refusal HistoryClaim := .ok honestLastClaim
  match scenario with
  | "accepted" =>
    unless ← expectClaim "the selected branch's suffix after the shared item"
        (lastFrom lastKeptShared selectedSuffix) honest do return 1
    unless ← expectClaim "the same suffix padded with irrelevant items"
        (lastFrom lastKeptShared paddedSelectedSuffix) honest do return 1
    unless ← expectClaim "the suffix after the first item, from the state kept there"
        (lastFrom lastKeptSelected afterSelectedSuffix) honest do return 1
    unless ← expectClaim "nothing after the item at the head"
        (lastFrom lastKeptHead ⟨[4], []⟩) honest do return 1
    unless ← expectTrue "the accepted sequence is the honest relevant history, in order"
        (decide (transactionsOf (lastFrom lastKeptShared selectedSuffix) = honestItems)) do
      return 1
    unless ← expectTrue "the accepted state is the honest state"
        (decide (stateOf (lastFrom lastKeptShared selectedSuffix) = honestState)) do return 1
    -- A suffix from the other branch rebuilds another state, whose root is not the honest one.
    unless ← expectClaim "a suffix of the other branch under the head-committing state"
        (lastFrom lastKeptShared otherSuffix) refusedAt do return 1
    unless ← expectClaim "an empty suffix after the shared item"
        (lastFrom lastKeptShared ⟨[1], []⟩) refusedAt do return 1
    IO.println s!"accepted the kept item {reprStr lastKeptShared.id} holds the state {reprStr lastKeptShared.state}; the suffix {reprStr (ids selectedSuffix.transactions)} is folded from it, with irrelevant items ignored, and rebuilds {reprStr honestState}, the root of the honest state output; the accepted history is {reprStr (ids honestItems)}, the honest relevant history in order; the other branch's suffix {reprStr (ids otherSuffix.transactions)} rebuilds another state and is refused"
    return 0
  | "not-extending" =>
    unless ← expectClaim "the honest suffix offered for the same kept item"
        (lastFrom lastKeptShared selectedSuffix) honest do return 1
    unless ← expectClaim "a suffix that starts after another id, linked and rebuilding the honest root"
        (lastFrom lastKeptShared misstartedSuffix) refusedAt do return 1
    unless ← expectClaim "a suffix that skips the first item of the branch"
        (lastFrom lastKeptShared skippingSuffix) refusedAt do return 1
    unless ← expectClaim "the suffix after the first item, offered for the shared item"
        (lastFrom lastKeptShared afterSelectedSuffix) refusedAt do return 1
    unless ← expectClaim "an absent suffix"
        (acceptSuffix lastPolicy lastLinks publications selected verifiedProvider (fun _ => none)
          lastKeptShared) refusedAt do return 1
    -- The root the refused offers would rebuild is the honest one: only the checks refuse them.
    unless ← expectTrue "the refused suffixes rebuild the honest root"
        (decide (lastPolicy.historyRoot
          ((relevantSuffix lastPolicy misstartedSuffix).foldl lastPolicy.fold lastKeptShared.state) =
            honestAppRoot ∧
          lastPolicy.historyRoot
            ((relevantSuffix lastPolicy skippingSuffix).foldl lastPolicy.fold lastKeptShared.state) =
            honestAppRoot)) do return 1
    IO.println s!"not-extending the offers starting after {reprStr misstartedSuffix.start} and skipping {reprStr (ids [selectedFirst])} would rebuild the honest root {reprStr honestAppRoot} from the kept state {reprStr lastKeptShared.state}; the first does not start at the kept item {reprStr lastKeptShared.id} and the second's first relevant item names {reprStr (treePredecessor selectedSecond)}, not it: both are refused at the selected point"
    return 0
  | "other-branch" =>
    -- Under a state that commits to no item the other branch's suffix, linked from the shared
    -- item, rebuilds the honest root: the accepted sequence is the other branch's.
    let accepted := countFrom countKeptShared otherSuffix
    unless ← expectClaim "the other branch's suffix under the count state" accepted
        (.ok (countClaim otherBranch)) do return 1
    unless ← expectTrue "the accepted sequence is not the honest relevant history"
        (decide (transactionsOf accepted ≠ honestItems)) do return 1
    unless ← expectTrue "the honest state is rebuilt all the same"
        (decide (countPolicy.historyRoot (stateOf accepted) = honestAppRoot)) do return 1
    unless ← expectTrue "the state commits to no item"
        (decide (countLinks.headId (stateOf accepted) = none)) do return 1
    -- The selected branch's own suffix is accepted too: the count cannot tell the branches.
    unless ← expectClaim "the selected branch's suffix under the count state"
        (countFrom countKeptShared selectedSuffix) (.ok (countClaim honestItems)) do return 1
    -- The head-committing state refuses the other branch's suffix.
    unless ← expectClaim "the other branch's suffix under the head-committing state"
        (lastFrom lastKeptShared otherSuffix) refusedAt do return 1
    IO.println s!"other-branch the count state {reprStr (stateOf accepted)} commits to no item: the suffix {reprStr (ids otherSuffix.transactions)} of the other branch is linked from {reprStr lastKeptShared.id} and rebuilds the honest root, so {reprStr (ids (transactionsOf accepted))} is accepted although the honest relevant history is {reprStr (ids honestItems)}; the head-committing state refuses it"
    return 0
  | "unlinked" =>
    let variant := acceptSuffixUsing verifySuffixWithoutLinks lastPolicy lastLinks publications
      selected verifiedProvider (suffixOffer skippingSuffix) lastKeptShared
    unless ← expectClaim "the honest suffix offered for the same kept item"
        (lastFrom lastKeptShared selectedSuffix) honest do return 1
    unless ← expectClaim "the suffix skipping an honest item, link check removed" variant
        (.ok (lastClaim skippedBranch)) do return 1
    unless ← expectTrue "the accepted sequence skips the first item of the branch"
        (decide (transactionsOf variant = skippedBranch ∧ transactionsOf variant ≠ honestItems)) do
      return 1
    unless ← expectTrue "it ends at the honest head and rebuilds the honest state"
        (decide (stateOf variant = honestState)) do return 1
    unless ← expectClaim "the same offer under the real link check"
        (lastFrom lastKeptShared skippingSuffix) refusedAt do return 1
    IO.println s!"unlinked without the link check the suffix {reprStr (ids skippingSuffix.transactions)} is accepted: it ends at the honest head {reprStr (ids [selectedSecond])}, rebuilds {reprStr honestState} and skips {reprStr (ids [selectedFirst])}, so the accepted history is {reprStr (ids (transactionsOf variant))} instead of {reprStr (ids honestItems)}; the real check refuses it because its first item names {reprStr (treePredecessor selectedSecond)}, not {reprStr lastKeptShared.id}"
    return 0
  | "rollback-discard" =>
    let kept := [lastKeptShared, lastKeptOther]
    let (chosen, rest) := reconcileKept onSelectedChain selected (honestRoot selected) kept
    unless ← expectTrue "the newest kept item is on the other branch and is discarded"
        (decide (chosen = some lastKeptShared ∧ rest = [lastKeptShared])) do return 1
    unless ← expectTrue "the two kept states are distinguishable"
        (decide (lastKeptShared.state ≠ lastKeptOther.state)) do return 1
    unless ← expectClaim "the suffix after the confirmed item is folded from its state"
        (afterRollback kept selectedSuffix) honest do return 1
    unless ← expectTrue "no state of the discarded item enters the claim"
        (decide (stateOf (afterRollback kept selectedSuffix) = honestState ∧
          lastKeptOther.state ≠ honestState)) do return 1
    unless ← expectClaim "the suffix offered after the discarded item"
        (afterRollback kept afterOtherSuffix) refusedAt do return 1
    unless ← expectTrue "an item that is on the chain is kept with everything older"
        (decide (reconcileKept onSelectedChain selected (honestRoot selected)
          [lastKeptShared, lastKeptSelected] = (some lastKeptSelected,
            [lastKeptShared, lastKeptSelected]))) do return 1
    -- Nothing is left to fold: the claim carries the chosen item's state, and the discarded tip's
    -- state would rebuild another root.
    let tips := [lastKeptHead, lastKeptOtherHead]
    unless ← expectTrue "the head item is chosen and the other branch's head is discarded"
        (decide (reconcileKept onSelectedChain selected (honestRoot selected) tips =
          (some lastKeptHead, [lastKeptHead]) ∧ lastKeptHead.state ≠ lastKeptOtherHead.state)) do
      return 1
    unless ← expectClaim "an empty suffix after the chosen item carries its state"
        (afterRollback tips ⟨[4], []⟩) honest do return 1
    unless ← expectClaim "an empty suffix after the discarded tip would carry its state"
        (afterRollback tips ⟨[5], []⟩) refusedAt do return 1
    unless ← expectClaim "nothing confirmed: the full history is the terminal's fall-back"
        (afterRollback [lastKeptOther] selectedSuffix) refusedAt do return 1
    IO.println s!"rollback-discard of the kept items {reprStr (kept.map (·.id))} the newest {reprStr lastKeptOther.id} is not on the chain at the selected point, so it and its state {reprStr lastKeptOther.state} are discarded; the suffix is folded from {reprStr lastKeptShared.id}, whose state {reprStr lastKeptShared.state} gives {reprStr honestState}, and the accepted history is {reprStr (ids honestItems)}"
    return 0
  | "keep-excluded" =>
    let kept := [countKeptShared, countKeptOther]
    let variant := acceptAfterRollbackUsing keepNewest countPolicy countLinks onSelectedChain
      publications selected verifiedProvider (suffixOffer afterOtherSuffix) kept
    unless ← expectClaim "the reconciliation that keeps the excluded newest item" variant
        (.ok (countClaim otherBranch)) do return 1
    unless ← expectTrue "its accepted history is the other branch's, not the honest one"
        (decide (transactionsOf variant = otherBranch ∧ transactionsOf variant ≠ honestItems)) do
      return 1
    unless ← expectTrue "the item it kept is not on the chain at the selected point"
        (decide (onSelectedChain (honestRoot selected) countKeptOther.id = false)) do return 1
    let real := acceptAfterRollback countPolicy countLinks onSelectedChain publications selected
      verifiedProvider (suffixOffer afterOtherSuffix) kept
    unless ← expectClaim "the real reconciliation, same offer" real refusedAt do return 1
    unless ← expectTrue "it discards that item"
        (decide (reconcileKept onSelectedChain selected (honestRoot selected) kept =
          (some countKeptShared, [countKeptShared]))) do return 1
    IO.println s!"keep-excluded keeping the newest kept item {reprStr countKeptOther.id}, which is not on the chain, folds {reprStr (ids afterOtherSuffix.transactions)} after it from its state {reprStr countKeptOther.state} and accepts {reprStr (ids (transactionsOf variant))} instead of {reprStr (ids honestItems)}; the real reconciliation discards it and refuses that offer"
    return 0
  | _ =>
    IO.eprintln "unknown history-suffix scenario; choose accepted, not-extending, other-branch, unlinked, rollback-discard or keep-excluded"
    return 64

end Lockness.Sim
