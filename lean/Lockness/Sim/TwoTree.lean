import Lockness.Counterexamples.TwoTreeRefutation

namespace Lockness.Sim
open Counterexamples Counterexamples.AppExamples Counterexamples.LedgerExamples
open Counterexamples.VerdictExamples Counterexamples.CompletenessExamples
open Counterexamples.TwoTreeExamples

private def expectMember (label : String) (actual expected : Except Refusal MemberClaim) :
    IO Bool := do
  if decide (actual = expected) then return true
  IO.eprintln s!"unexpected two-tree outcome: {label} {reprStr actual}; expected {reprStr expected}"
  return false

private def refusedAt : Except Refusal MemberClaim := .error (.evidenceFailure selected)

-- The expected outcome is the honest ledger's: the claim for an entry stored under the key of the
-- requested tree, or a refusal when no stored entry sits there. It never comes from a verifier.
private def expectedFor (tree : Tree) (key : IndexKey) : Except Refusal MemberClaim :=
  match honestClaim tree key with
  | some claim => .ok claim
  | none => refusedAt

private def provenance : IO Bool := do
  -- Root provenance: root acceptance from publications alone, never from an answer.
  let .ok independentRoot := acceptRoot treePolicy publications selected | return false
  unless decide (independentRoot = honestRoot selected ∧
      honestCombine addressTreeRoot assetTreeRoot = independentRoot ∧
      independentRoot ≠ addressTreeRoot ∧ independentRoot ≠ assetTreeRoot) do return false
  IO.println s!"accepted-root={reprStr independentRoot} combined-from address-tree-root={reprStr addressTreeRoot} asset-tree-root={reprStr assetTreeRoot}"
  return true

-- Every key of every stored output of one tree: the real acceptance gives the ledger's claim.
private def allMembers (tree : Tree) : IO Bool := do
  let mut count := 0
  for entry in storedEntries do
    for key in keysAt tree entry do
      unless ← expectMember s!"{reprStr tree} key {reprStr key}"
          (acceptMember treePolicy honestScheme publications selected tree key (honestAnswer entry))
          (expectedFor tree key) do return false
      unless decide (honestEntryAt tree key = some entry) do
        IO.eprintln s!"unexpected two-tree outcome: fixture key {reprStr key} is not unique to its entry"
        return false
      count := count + 1
  unless count > 1 do
    IO.eprintln s!"unexpected two-tree outcome: only {count} stored members in the {reprStr tree} tree"
    return false
  IO.println s!"{reprStr tree} tree: {count} stored members accepted, each with the claim the ledger gives"
  return true

def twoTreeScenario (scenario : String) : IO UInt32 := do
  unless ← provenance do return 1
  match scenario with
  | "address-member" =>
    let key := addressKeyOf entry₃
    unless ← expectMember scenario
        (acceptMember treePolicy honestScheme publications selected .address key (honestAnswer entry₃))
        (expectedFor .address key) do return 1
    unless ← allMembers .address do return 1
    IO.println s!"address-member key={reprStr key} entry={reprStr entry₃} stored-in-ledger={decide (entry₃ ∈ storedLedger selected)} accepted against the combined root"
    return 0
  | "asset-member" =>
    let key := (assetKeysOf entry₂).head!
    unless ← expectMember scenario
        (acceptMember treePolicy honestScheme publications selected .asset key (honestAnswer entry₂))
        (expectedFor .asset key) do return 1
    unless ← allMembers .asset do return 1
    IO.println s!"asset-member key={reprStr key} entry={reprStr entry₂} stored-in-ledger={decide (entry₂ ∈ storedLedger selected)} accepted against the combined root"
    return 0
  | "substituted-tree-root" =>
    -- The provider keeps the honest address root and offers its own asset root for a leaf the
    -- ledger does not store; the pair no longer combines to the accepted root.
    unless ← expectMember scenario
        (acceptMember treePolicy honestScheme publications selected .asset forgedKey substitutedAnswer)
        (expectedFor .asset forgedKey) do return 1
    unless decide (honestCombine substitutedAnswer.addressRoot substitutedAnswer.assetRoot ≠ acceptedRoot) do
      return 1
    unless decide (checkLeafFor addressTreeRoot assetTreeRoot leafWitness forgedTreeRoot forgedKey
        (fixtureHash (objectBytes impostor)) = true ∧ impostor ∉ storedEntries) do return 1
    IO.println s!"substituted-tree-root offered-asset-root={reprStr forgedTreeRoot} combined={reprStr (honestCombine substitutedAnswer.addressRoot substitutedAnswer.assetRoot)} accepted-root={reprStr acceptedRoot}; the leaf checks under the offered root, the combination does not: refused, never accepted"
    return 0
  | "wrong-point" =>
    let answer := { honestAnswer entry₃ with point := otherPoint }
    let key := addressKeyOf entry₃
    unless ← expectMember scenario
        (acceptMember treePolicy honestScheme publications selected .address key answer) refusedAt do
      return 1
    unless decide (answer.point ≠ selected) do return 1
    IO.println s!"wrong-point answer-point={reprStr answer.point} selected={reprStr selected}; every other field honest: refused at the selected point"
    return 0
  | "one-tree-root" =>
    unless ← expectMember scenario
        (acceptMember treePolicy oneTreeScheme publications selected .asset forgedKey oneTreeAnswer)
        (.ok forgedClaim) do return 1
    unless ← expectMember "one-tree-root under the honest scheme"
        (acceptMember treePolicy honestScheme publications selected .asset forgedKey oneTreeAnswer)
        refusedAt do return 1
    unless decide (forgedClaim.entry ∉ storedLedger selected ∧
        honestClaim .asset forgedKey = none) do return 1
    unless decide (oneTreeScheme.combine addressTreeRoot assetTreeRoot =
        oneTreeScheme.combine addressTreeRoot forgedTreeRoot) do return 1
    IO.println s!"one-tree-root accepted entry={reprStr forgedClaim.entry} stored-in-ledger={decide (forgedClaim.entry ∈ storedLedger selected)}; combination of asset root {reprStr assetTreeRoot} equals combination of {reprStr forgedTreeRoot}: CombineBinding fails and unchanged MemberSoundness is refuted with every other premise held"
    return 0
  | "unhashed-leaf" =>
    unless ← expectMember scenario
        (acceptMember treePolicy honestScheme publications selected .address unhashedKey unhashedAnswer)
        refusedAt do return 1
    unless ← expectMember "unhashed-leaf variant"
        (acceptMemberUsing verifyMemberUnhashed treePolicy honestScheme publications selected
          .address unhashedKey unhashedAnswer) (.ok unhashedClaim) do return 1
    unless decide (unhashedClaim.entry ∉ storedLedger selected ∧
        honestEntryAt .address unhashedKey = some entry₁ ∧ unhashedClaim.entry ≠ entry₁) do return 1
    IO.println s!"unhashed-leaf served-output={reprStr unhashedAnswer.output} decodes-to={reprStr unhashedClaim.entry} stored-in-ledger={decide (unhashedClaim.entry ∈ storedLedger selected)}; the hashed check refuses it, the unhashed check accepts it and unchanged MemberSoundness is refuted with every premise held"
    return 0
  | _ =>
    IO.eprintln "unknown two-tree scenario; choose address-member, asset-member, substituted-tree-root, wrong-point, one-tree-root or unhashed-leaf"
    return 64

end Lockness.Sim
