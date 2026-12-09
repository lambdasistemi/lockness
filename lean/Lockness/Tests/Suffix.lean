import Lockness.SuffixProofs
import Lockness.Counterexamples.SuffixRefutation

namespace Lockness.Tests.Suffix
open Counterexamples Counterexamples.AppExamples Counterexamples.LedgerExamples
open Counterexamples.VerdictExamples Counterexamples.CompletenessExamples
open Counterexamples.HistoryExamples Counterexamples.SuffixExamples

-- Released declarations and signatures.
example (start : Bytes) (transactions : List Reconstruction) : SuffixAnswer := ⟨start, transactions⟩
example (id : Bytes) (history : List Reconstruction) (state : HistoryState) : KeptItem :=
  ⟨id, history, state⟩
example (itemId : Reconstruction → Bytes) (predecessor : Reconstruction → Option Bytes)
    (headId : HistoryState → Option Bytes) : HashChainLinks := ⟨itemId, predecessor, headId⟩
example : Suffixes = (Chainpoint → Option SuffixAnswer) := rfl
example : HashChainLinks → Option Bytes → List Reconstruction → Bool := linkedFrom
example : Policy → SuffixAnswer → List Reconstruction := relevantSuffix
example : Policy → HashChainLinks → Chainpoint → Root → KeptItem → SuffixAnswer →
    Except Refusal HistoryResult := verifySuffix
example : Policy → HashChainLinks → List Publication → Chainpoint → Provider → Suffixes →
    KeptItem → Except Refusal HistoryClaim := acceptSuffix
example : (Root → Bytes → Bool) → Chainpoint → Root → List KeptItem →
    Option KeptItem × List KeptItem := reconcileKept
example : Policy → HashChainLinks → (Root → Bytes → Bool) → List Publication → Chainpoint →
    Provider → Suffixes → List KeptItem → Except Refusal HistoryClaim := acceptAfterRollback

-- Ruled definitions, ascribed in full so that any change to one fails here.
example (links : HashChainLinks) (start : Option Bytes) (item : Reconstruction)
    (rest : List Reconstruction) :
    linkedFrom links start [] = true ∧
    linkedFrom links start (item :: rest) =
      (decide (links.predecessor item = start) &&
        linkedFrom links (some (links.itemId item)) rest) := ⟨rfl, rfl⟩
example (policy : Policy) (semantics : HistorySemantics) (kept : KeptItem) :
    KeptReached policy semantics kept ↔
      (∀ item ∈ kept.history, policy.relevant item = true) ∧
        semantics policy.initial kept.history kept.state := Iff.rfl
example (links : HashChainLinks) (kept : KeptItem) :
    KeptLinked links kept ↔
      linkedFrom links none kept.history = true ∧
        kept.history.getLast?.map links.itemId = some kept.id := Iff.rfl
example (policy : Policy) (links : HashChainLinks) :
    ItemIdBinding policy links ↔
      ∀ first second, policy.relevant first = true → policy.relevant second = true →
        links.itemId first = links.itemId second → first = second := Iff.rfl
example (policy : Policy) (links : HashChainLinks)
    (honestHistory : AppQuery → Chainpoint → List Reconstruction) :
    HonestLinked policy links honestHistory ↔
      ∀ point, linkedFrom links none ((honestHistory policy.query point).filter policy.relevant) =
        true := Iff.rfl
example (policy : Policy) (semantics : HistorySemantics) (links : HashChainLinks) :
    HeadCommitted policy semantics links ↔
      ∀ items state, (∀ item ∈ items, policy.relevant item = true) →
        semantics policy.initial items state → links.headId state = items.getLast?.map links.itemId :=
  Iff.rfl
example (policy : Policy) (publications : List Publication) (ledger : Ledger)
    (honestRoot : Chainpoint → Root) (carries : TxOut → Asset → Prop)
    (honestDatumRoot : Schema → TxOut → Option Root) (layout : KeyLayout) :
    AcceptancePremises policy publications ledger honestRoot carries honestDatumRoot layout ↔
      HonestRootCorrespondence policy publications honestRoot ∧
      ObjectEncodingFaithful policy ∧ AssetObservationSound policy carries ∧
      DatumObservationSound policy honestDatumRoot ∧
      ((WitnessSound policy ledger honestRoot ∧ OneShot ledger policy.asset carries) ∨
        (CompletenessSound policy ledger honestRoot layout ∧ AssetKeyLayout policy carries layout ∧
          policy.requireCompleteness = true)) := Iff.rfl
example (policy : Policy) (selectedPoint : Chainpoint) (claim : HistoryClaim) (ledger : Ledger)
    (honestRoot : Chainpoint → Root) (carries : TxOut → Asset → Prop)
    (honestDatumRoot : Schema → TxOut → Option Root) (semantics : HistorySemantics)
    (honestHistory : AppQuery → Chainpoint → List Reconstruction) :
    HonestStateClaim policy selectedPoint claim ledger honestRoot carries honestDatumRoot semantics
        honestHistory ↔
      claim.point = selectedPoint ∧ claim.ledgerRoot = honestRoot selectedPoint ∧
        claim.query = policy.query ∧
        ∃ entry honestState, entry ∈ ledger selectedPoint ∧ carries entry.2 policy.asset ∧
          (∀ other ∈ ledger selectedPoint, carries other.2 policy.asset → other = entry) ∧
          honestDatumRoot policy.schema entry.2 = some claim.appRoot ∧
          semantics policy.initial
            ((honestHistory policy.query selectedPoint).filter policy.relevant) honestState ∧
          claim.result.state = honestState ∧ policy.historyRoot honestState = claim.appRoot :=
  Iff.rfl
example (operation : SuffixOperation) :
    SuffixStateSoundness operation ↔
      ∀ (policy : Policy) (links : HashChainLinks) (publications : List Publication)
        (selectedPoint : Chainpoint) (provider : Provider) (suffixes : Suffixes)
        (kept : KeptItem) (claim : HistoryClaim) (ledger : Ledger)
        (honestRoot : Chainpoint → Root) (carries : TxOut → Asset → Prop)
        (honestDatumRoot : Schema → TxOut → Option Root) (layout : KeyLayout)
        (semantics : HistorySemantics)
        (honestHistory : AppQuery → Chainpoint → List Reconstruction),
        AcceptancePremises policy publications ledger honestRoot carries honestDatumRoot layout →
        FoldDeterministic policy semantics → StateRootCollisionResistant policy semantics →
        HistoryCommitted policy ledger carries honestDatumRoot semantics honestHistory →
        ((∀ item ∈ kept.history, policy.relevant item = true) ∧
          semantics policy.initial kept.history kept.state) →
        operation policy links publications selectedPoint provider suffixes kept = .ok claim →
        HonestStateClaim policy selectedPoint claim ledger honestRoot carries honestDatumRoot
          semantics honestHistory := Iff.rfl
example (operation : SuffixOperation) :
    SuffixSequenceSoundness operation ↔
      ∀ (policy : Policy) (links : HashChainLinks) (publications : List Publication)
        (selectedPoint : Chainpoint) (provider : Provider) (suffixes : Suffixes)
        (kept : KeptItem) (claim : HistoryClaim) (ledger : Ledger)
        (honestRoot : Chainpoint → Root) (carries : TxOut → Asset → Prop)
        (honestDatumRoot : Schema → TxOut → Option Root) (layout : KeyLayout)
        (semantics : HistorySemantics)
        (honestHistory : AppQuery → Chainpoint → List Reconstruction),
        AcceptancePremises policy publications ledger honestRoot carries honestDatumRoot layout →
        FoldDeterministic policy semantics → StateRootCollisionResistant policy semantics →
        HistoryCommitted policy ledger carries honestDatumRoot semantics honestHistory →
        (∀ first second, policy.relevant first = true → policy.relevant second = true →
          links.itemId first = links.itemId second → first = second) →
        (∀ point, linkedFrom links none
          ((honestHistory policy.query point).filter policy.relevant) = true) →
        (∀ items state, (∀ item ∈ items, policy.relevant item = true) →
          semantics policy.initial items state →
          links.headId state = items.getLast?.map links.itemId) →
        ((∀ item ∈ kept.history, policy.relevant item = true) ∧
          semantics policy.initial kept.history kept.state) →
        (linkedFrom links none kept.history = true ∧
          kept.history.getLast?.map links.itemId = some kept.id) →
        operation policy links publications selectedPoint provider suffixes kept = .ok claim →
        HonestStateClaim policy selectedPoint claim ledger honestRoot carries honestDatumRoot
          semantics honestHistory ∧
        claim.result.transactions =
          (honestHistory policy.query selectedPoint).filter policy.relevant := Iff.rfl
example (verify : SuffixCheck) :
    SuffixRefusal verify ↔
      ∀ policy links selectedPoint appRoot kept answer,
        (answer.start ≠ kept.id ∨
          linkedFrom links (some kept.id) (answer.transactions.filter policy.relevant) = false) →
        verify policy links selectedPoint appRoot kept answer =
          .error (.evidenceFailure selectedPoint) := Iff.rfl
example (policy : Policy) (links : HashChainLinks) (inclusion : Root → Bytes → Bool)
    (honestRoot : Chainpoint → Root) (honestHistory : AppQuery → Chainpoint → List Reconstruction)
    (selectedPoint : Chainpoint) :
    InclusionSound policy links inclusion honestRoot honestHistory selectedPoint ↔
      ∀ id, inclusion (honestRoot selectedPoint) id = true →
        ∃ item ∈ (honestHistory policy.query selectedPoint).filter policy.relevant,
          links.itemId item = id := Iff.rfl
example (reconcile : Reconciliation) :
    CachedItemRollback reconcile ↔
      (∀ inclusion selectedPoint root kept chosen rest,
        reconcile inclusion selectedPoint root kept = (some chosen, rest) →
          ∃ newer, kept = rest ++ newer ∧ rest.getLast? = some chosen ∧
            inclusion root chosen.id = true ∧ ∀ item ∈ newer, inclusion root item.id = false) ∧
      (∀ inclusion selectedPoint root kept,
        (reconcile inclusion selectedPoint root kept).1 = none ↔
          ∀ item ∈ kept, inclusion root item.id = false) ∧
      ∀ policy links inclusion honestRoot honestHistory selectedPoint kept chosen rest,
        InclusionSound policy links inclusion honestRoot honestHistory selectedPoint →
        reconcile inclusion selectedPoint (honestRoot selectedPoint) kept = (some chosen, rest) →
          ∃ item ∈ (honestHistory policy.query selectedPoint).filter policy.relevant,
            links.itemId item = chosen.id := Iff.rfl
example (reconcile : Reconciliation) (operation : AfterRollbackOperation) :
    AfterRollbackUsesChosen reconcile operation ↔
      ∀ policy links inclusion publications selectedPoint provider suffixes kept claim,
        operation policy links inclusion publications selectedPoint provider suffixes kept =
          .ok claim →
        ∃ chosen rest suffix root,
          acceptContextRoot policy publications selectedPoint = .ok root ∧ claim.ledgerRoot = root ∧
          reconcile inclusion selectedPoint root kept = (some chosen, rest) ∧
          inclusion root chosen.id = true ∧
          suffixes selectedPoint = some suffix ∧
          claim.result.transactions = chosen.history ++ suffix.transactions.filter policy.relevant ∧
          claim.result.state =
            (suffix.transactions.filter policy.relevant).foldl policy.fold chosen.state := Iff.rfl
example (reconcile : Reconciliation) (operation : AfterRollbackOperation) :
    AfterRollbackChosenOnChain reconcile operation ↔
      ∀ policy links inclusion publications selectedPoint provider suffixes kept claim honestRoot
        honestHistory,
        HonestRootCorrespondence policy publications honestRoot →
        InclusionSound policy links inclusion honestRoot honestHistory selectedPoint →
        operation policy links inclusion publications selectedPoint provider suffixes kept =
          .ok claim →
        ∃ chosen rest, reconcile inclusion selectedPoint (honestRoot selectedPoint) kept =
            (some chosen, rest) ∧
          ∃ item ∈ (honestHistory policy.query selectedPoint).filter policy.relevant,
            links.itemId item = chosen.id := Iff.rfl
example (operation : AfterRollbackOperation) :
    AfterRollbackSequenceSound operation ↔
      ∀ (policy : Policy) (links : HashChainLinks) (inclusion : Root → Bytes → Bool)
        (publications : List Publication) (selectedPoint : Chainpoint) (provider : Provider)
        (suffixes : Suffixes) (kept : List KeptItem) (claim : HistoryClaim) (ledger : Ledger)
        (honestRoot : Chainpoint → Root) (carries : TxOut → Asset → Prop)
        (honestDatumRoot : Schema → TxOut → Option Root) (layout : KeyLayout)
        (semantics : HistorySemantics)
        (honestHistory : AppQuery → Chainpoint → List Reconstruction),
        AcceptancePremises policy publications ledger honestRoot carries honestDatumRoot layout →
        FoldDeterministic policy semantics → StateRootCollisionResistant policy semantics →
        HistoryCommitted policy ledger carries honestDatumRoot semantics honestHistory →
        ItemIdBinding policy links → HonestLinked policy links honestHistory →
        HeadCommitted policy semantics links →
        (∀ item ∈ kept, KeptReached policy semantics item ∧ KeptLinked links item) →
        operation policy links inclusion publications selectedPoint provider suffixes kept =
          .ok claim →
        HonestStateClaim policy selectedPoint claim ledger honestRoot carries honestDatumRoot
          semantics honestHistory ∧
        claim.result.transactions =
          (honestHistory policy.query selectedPoint).filter policy.relevant := Iff.rfl

-- The counterexample compositions are the production ones when given the real parts, so each
-- variant differs from production only in the part it replaces.
example : acceptSuffixUsing verifySuffix = acceptSuffix := rfl
example : acceptAfterRollbackUsing reconcileKept = acceptAfterRollback := rfl

-- Ruled executable definitions: selection by a filter, the three refusals, the cut kept list.
example (policy : Policy) (answer : SuffixAnswer) :
    relevantSuffix policy answer = answer.transactions.filter policy.relevant := rfl
example (policy : Policy) (links : HashChainLinks) (selectedPoint : Chainpoint) (appRoot : Root)
    (kept : KeptItem) (answer : SuffixAnswer) :
    verifySuffix policy links selectedPoint appRoot kept answer =
      (if answer.start = kept.id then
        if linkedFrom links (some kept.id) (relevantSuffix policy answer) = true then
          if policy.historyRoot ((relevantSuffix policy answer).foldl policy.fold kept.state) =
              appRoot then
            .ok ⟨kept.history ++ relevantSuffix policy answer,
              (relevantSuffix policy answer).foldl policy.fold kept.state⟩
          else .error (.evidenceFailure selectedPoint)
        else .error (.evidenceFailure selectedPoint)
      else .error (.evidenceFailure selectedPoint)) := rfl

-- Fixture provenance: the checking root is accepted independently and differs from the
-- provider's root; the honest ledger and datum root are not read from acceptance.
example : acceptRoot lastPolicy publications selected = .ok (honestRoot selected) := by decide
example : providerRootA ≠ honestRoot selected := by decide
example : honestDatumRoot schema entry₁.2 = some honestAppRoot := by decide
example : (treeHistory lastPolicy.query selected).length = 3 := by decide
example : [sharedItem, selectedFirst, selectedSecond, otherFirst, otherSecond].Nodup ∧
    lastPolicy.relevant foreignItem = false ∧ countPolicy.relevant foreignItem = false := by decide
-- The tree: two branches share the first item and continue differently.
example : treePredecessor selectedFirst = treePredecessor otherFirst ∧
    treePredecessor selectedFirst = some (treeId sharedItem) ∧
    treePredecessor otherSecond = some (treeId otherFirst) := by decide
-- The honest claim is read from the honest history and the semantics, not from acceptance.
example : honestLastClaim.result = ⟨[sharedItem, selectedFirst, selectedSecond], [4]⟩ := by decide
-- The kept states of the first fixture are distinguishable.
example : lastKeptShared.state ≠ lastKeptOther.state ∧ lastKeptShared.state ≠ lastKeptSelected.state ∧
    lastKeptSelected.state ≠ lastKeptOther.state := by decide

-- Joint inhabitation: every premise of the state and sequence guarantees, and the honest
-- acceptance of the selected branch's suffix after the shared item, on one input.
theorem suffix_inhabited :
    AcceptancePremises lastPolicy publications (ledgerFor false) honestRoot carries honestDatumRoot
      layout ∧
    FoldDeterministic lastPolicy lastSemantics ∧ StateRootCollisionResistant lastPolicy lastSemantics ∧
    HistoryCommitted lastPolicy (ledgerFor false) carries honestDatumRoot lastSemantics treeHistory ∧
    ItemIdBinding lastPolicy lastLinks ∧ HonestLinked lastPolicy lastLinks treeHistory ∧
    HeadCommitted lastPolicy lastSemantics lastLinks ∧
    (∀ kept ∈ [lastKeptShared, lastKeptSelected, lastKeptOther, lastKeptHead, lastKeptOtherHead],
      KeptReached lastPolicy lastSemantics kept ∧ KeptLinked lastLinks kept) ∧
    acceptSuffix lastPolicy lastLinks publications selected verifiedProvider
      (suffixOffer selectedSuffix) lastKeptShared = .ok honestLastClaim :=
  ⟨last_premises.1, last_premises.2.1, last_premises.2.2.1, last_premises.2.2.2.1,
    last_premises.2.2.2.2.1, last_premises.2.2.2.2.2.1, last_premises.2.2.2.2.2.2,
    last_kept_reached_linked, by decide⟩

-- The same premises hold for the count fixture except the head premise, which fails there, and
-- the suffix of the other branch is accepted all the same.
theorem suffix_other_branch_inhabited :
    AcceptancePremises countPolicy publications (ledgerFor false) honestRoot carries honestDatumRoot
      layout ∧
    FoldDeterministic countPolicy countSemantics ∧
    StateRootCollisionResistant countPolicy countSemantics ∧
    HistoryCommitted countPolicy (ledgerFor false) carries honestDatumRoot countSemantics
      treeHistory ∧
    ItemIdBinding countPolicy countLinks ∧ HonestLinked countPolicy countLinks treeHistory ∧
    ¬ HeadCommitted countPolicy countSemantics countLinks ∧
    acceptSuffix countPolicy countLinks publications selected verifiedProvider
      (suffixOffer otherSuffix) countKeptShared = .ok (countClaim otherBranch) ∧
    (countClaim otherBranch).result.transactions ≠
      (treeHistory countPolicy.query selected).filter countPolicy.relevant :=
  ⟨count_premises.1, count_premises.2.1, count_premises.2.2.1, count_premises.2.2.2.1,
    count_premises.2.2.2.2.1, count_premises.2.2.2.2.2.1, count_premises.2.2.2.2.2.2,
    by decide, by decide⟩

-- The link check removed: every premise of the sequence guarantee, including the head premise,
-- and an accepted suffix that skips an honest item and ends at the honest head, through the ledger
-- check, the root accepted in context and the datum root of the state output. The real check
-- refuses that offer.
theorem suffix_unlinked_inhabited :
    AcceptancePremises lastPolicy publications (ledgerFor false) honestRoot carries honestDatumRoot
      layout ∧
    FoldDeterministic lastPolicy lastSemantics ∧ StateRootCollisionResistant lastPolicy lastSemantics ∧
    HistoryCommitted lastPolicy (ledgerFor false) carries honestDatumRoot lastSemantics treeHistory ∧
    ItemIdBinding lastPolicy lastLinks ∧ HonestLinked lastPolicy lastLinks treeHistory ∧
    HeadCommitted lastPolicy lastSemantics lastLinks ∧
    KeptReached lastPolicy lastSemantics lastKeptShared ∧ KeptLinked lastLinks lastKeptShared ∧
    acceptSuffixUsing verifySuffixWithoutLinks lastPolicy lastLinks publications selected
      verifiedProvider (suffixOffer skippingSuffix) lastKeptShared = .ok (lastClaim skippedBranch) ∧
    (lastClaim skippedBranch).result.transactions ≠
      (treeHistory lastPolicy.query selected).filter lastPolicy.relevant ∧
    (lastClaim skippedBranch).ledgerRoot = honestRoot selected ∧
    (lastClaim skippedBranch).appRoot = honestAppRoot ∧
    acceptSuffix lastPolicy lastLinks publications selected verifiedProvider
      (suffixOffer skippingSuffix) lastKeptShared = .error (.evidenceFailure selected) :=
  ⟨last_premises.1, last_premises.2.1, last_premises.2.2.1, last_premises.2.2.2.1,
    last_premises.2.2.2.2.1, last_premises.2.2.2.2.2.1, last_premises.2.2.2.2.2.2,
    (last_kept_reached_linked lastKeptShared (by simp)).1,
    (last_kept_reached_linked lastKeptShared (by simp)).2, by decide, by decide, rfl, rfl,
    by decide⟩

-- The honest suffix, with extras before, between and after its relevant items, from each kept
-- item of the selected branch, and nothing from the item at the head.
def refusedAtSelected : Except Refusal HistoryClaim := .error (.evidenceFailure selected)

example : acceptSuffix lastPolicy lastLinks publications selected verifiedProvider
    (suffixOffer paddedSelectedSuffix) lastKeptShared = .ok honestLastClaim := by decide
example : acceptSuffix lastPolicy lastLinks publications selected verifiedProvider
    (suffixOffer afterSelectedSuffix) lastKeptSelected = .ok honestLastClaim := by decide
example : acceptSuffix lastPolicy lastLinks publications selected verifiedProvider
    (suffixOffer ⟨[4], []⟩) lastKeptHead = .ok honestLastClaim := by decide
-- A suffix that does not start at the kept item, or is not linked from it, is refused at the
-- selected point; so is one that rebuilds a root other than the honest one.
example : acceptSuffix lastPolicy lastLinks publications selected verifiedProvider
    (suffixOffer misstartedSuffix) lastKeptShared = refusedAtSelected := by decide
example : acceptSuffix lastPolicy lastLinks publications selected verifiedProvider
    (suffixOffer skippingSuffix) lastKeptShared = refusedAtSelected := by decide
example : acceptSuffix lastPolicy lastLinks publications selected verifiedProvider
    (suffixOffer otherSuffix) lastKeptShared = refusedAtSelected := by decide
example : acceptSuffix lastPolicy lastLinks publications selected verifiedProvider
    (suffixOffer ⟨[1], []⟩) lastKeptShared = refusedAtSelected := by decide
example : acceptSuffix lastPolicy lastLinks publications selected verifiedProvider
    (suffixOffer afterOtherSuffix) lastKeptShared = refusedAtSelected := by decide
-- An absent suffix is refused once the state output checks; earlier boundaries keep precedence.
example : acceptSuffix lastPolicy lastLinks publications selected verifiedProvider (fun _ => none)
    lastKeptShared = refusedAtSelected := by decide
example : acceptSuffix lastPolicy lastLinks [] selected verifiedProvider
    (suffixOffer selectedSuffix) lastKeptShared = .error (.noRoot selected) := by decide
example : acceptSuffix lastPolicy lastLinks publications selected (fun _ => none)
    (suffixOffer selectedSuffix) lastKeptShared = .error (.unavailablePoint selected) := by decide
-- The refusals of verifySuffix hold for every root and state.
theorem verify_refuses_not_extending : SuffixRefusal verifySuffix := verify_suffix_refusal
-- The real path refuses every witness input that a variant or the mutated source accepts.
example : acceptSuffix lastPolicy lastLinks publications selected verifiedProvider
    (suffixOffer skippingSuffix) lastKeptShared = refusedAtSelected := by decide
example : acceptSuffix countPolicy countLinks publications selected verifiedProvider
    (suffixOffer otherSuffix) countKeptShared = .ok (countClaim otherBranch) := by decide

-- Reconciliation, kept items oldest first: the newest confirmed item, positionally.
example : reconcileKept onSelectedChain selected (honestRoot selected) [] = (none, []) := by decide
example : reconcileKept onSelectedChain selected (honestRoot selected)
    [lastKeptShared, lastKeptSelected] = (some lastKeptSelected, [lastKeptShared, lastKeptSelected]) := by
  decide
example : reconcileKept onSelectedChain selected (honestRoot selected)
    [lastKeptShared, lastKeptOther] = (some lastKeptShared, [lastKeptShared]) := by decide
example : reconcileKept onSelectedChain selected (honestRoot selected)
    [lastKeptShared, lastKeptOther, lastKeptOther] = (some lastKeptShared, [lastKeptShared]) := by
  decide
example : reconcileKept onSelectedChain selected (honestRoot selected) [lastKeptOther] =
    (none, []) := by decide
-- The check reads the root it is given: another root confirms nothing.
example : reconcileKept onSelectedChain selected providerRootA [lastKeptShared, lastKeptSelected] =
    (none, []) := by decide
example : (reconcileKept onSelectedChain selected (honestRoot selected)
    [lastKeptShared, lastKeptOther]).1 = some lastKeptShared ∧
    lastKeptShared.state ≠ lastKeptOther.state := by decide

-- Acceptance after rollback: the other branch's newest kept item is discarded, the suffix is
-- folded from the shared item's state, and the claim is the honest one.
example : acceptAfterRollback lastPolicy lastLinks onSelectedChain publications selected
    verifiedProvider (suffixOffer selectedSuffix) [lastKeptShared, lastKeptOther] =
    .ok honestLastClaim := by decide
example : acceptAfterRollback lastPolicy lastLinks onSelectedChain publications selected
    verifiedProvider (suffixOffer afterSelectedSuffix) [lastKeptShared, lastKeptSelected] =
    .ok honestLastClaim := by decide
-- Nothing confirmed: the full history is the terminal's fall-back, and the answer is a refusal.
example : acceptAfterRollback lastPolicy lastLinks onSelectedChain publications selected
    verifiedProvider (suffixOffer selectedSuffix) [lastKeptOther] = refusedAtSelected := by decide
example : acceptAfterRollback lastPolicy lastLinks onSelectedChain publications selected
    verifiedProvider (suffixOffer selectedSuffix) [] = refusedAtSelected := by decide
-- A suffix started after the discarded item is not the suffix after the chosen one.
example : acceptAfterRollback lastPolicy lastLinks onSelectedChain publications selected
    verifiedProvider (suffixOffer afterOtherSuffix) [lastKeptShared, lastKeptOther] =
    refusedAtSelected := by decide
-- The chosen item's state is the seed: with nothing to fold the claim carries exactly it, and an
-- offer from the discarded tip, whose state differs, rebuilds another root.
example : reconcileKept onSelectedChain selected (honestRoot selected)
    [lastKeptHead, lastKeptOtherHead] = (some lastKeptHead, [lastKeptHead]) := by decide
example : lastKeptHead.state ≠ lastKeptOtherHead.state := by decide
example : acceptAfterRollback lastPolicy lastLinks onSelectedChain publications selected
    verifiedProvider (suffixOffer ⟨[4], []⟩) [lastKeptHead, lastKeptOtherHead] =
    .ok honestLastClaim := by decide
example : acceptAfterRollback lastPolicy lastLinks onSelectedChain publications selected
    verifiedProvider (suffixOffer ⟨[5], []⟩) [lastKeptHead, lastKeptOtherHead] =
    refusedAtSelected := by decide
-- Earlier boundaries keep their precedence over the reconciliation.
example : acceptAfterRollback lastPolicy lastLinks onSelectedChain [] selected verifiedProvider
    (suffixOffer selectedSuffix) [lastKeptShared] = .error (.noRoot selected) := by decide

-- The inclusion check of the fixture is sound at the honest root, and the discarded item is not
-- on the honest history.
example : InclusionSound lastPolicy lastLinks onSelectedChain honestRoot treeHistory selected :=
  on_chain_sound lastPolicy lastLinks rfl rfl
example : onSelectedChain (honestRoot selected) (treeId otherFirst) = false ∧
    onSelectedChain (honestRoot selected) (treeId selectedFirst) = true := by decide

-- Each in-model variant changes its witness outcome and refutes its unchanged guarantee.
example : acceptSuffixUsing verifySuffixWithoutLinks lastPolicy lastLinks publications selected
    verifiedProvider (suffixOffer skippingSuffix) lastKeptShared =
    .ok (lastClaim skippedBranch) := by decide
theorem withoutLinks_refutes :
    ¬ SuffixSequenceSoundness (acceptSuffixUsing verifySuffixWithoutLinks) :=
  skipped_item_refutes_sequence _ (by decide)
theorem otherBranch_refutes :
    ¬ SuffixSequenceSoundnessUnder (fun _ _ _ => True) acceptSuffix :=
  other_branch_refutes_sequence _ (by decide)
theorem withoutLinks_not_refusing : ¬ SuffixRefusal verifySuffixWithoutLinks := by
  intro refusal
  have refused := refusal lastPolicy lastLinks selected honestAppRoot lastKeptShared skippingSuffix
    (Or.inr (by decide))
  exact absurd refused (by decide)
example : acceptSuffixUsing verifySuffixWithoutRoot lastPolicy lastLinks publications selected
    verifiedProvider (suffixOffer otherSuffix) lastKeptShared = .ok (lastClaim otherBranch) := by
  decide
theorem withoutRoot_refutes : ¬ SuffixStateSoundness (acceptSuffixUsing verifySuffixWithoutRoot) :=
  wrong_root_refutes_state_soundness _ (by decide)
theorem withoutStart_not_refusing : ¬ SuffixRefusal verifySuffixWithoutStart :=
  misstarted_accepted_refutes_refusal _ ⟨[sharedItem, selectedFirst, selectedSecond], [4]⟩ (by decide)
example : acceptAfterRollbackUsing keepNewest countPolicy countLinks onSelectedChain publications
    selected verifiedProvider (suffixOffer afterOtherSuffix) [countKeptShared, countKeptOther] =
    .ok (countClaim otherBranch) := by decide
theorem keepNewest_refutes_reconciliation : ¬ CachedItemRollback keepNewest :=
  keep_excluded_refutes_reconciliation keepNewest keepNewest_keeps_excluded
theorem keepNewest_refutes_rollback :
    ¬ AfterRollbackUsesChosen keepNewest (acceptAfterRollbackUsing keepNewest) :=
  keep_excluded_refutes_rollback _ _ keepNewest_keeps_excluded (by decide)
theorem keepNewest_refutes_chosen_on_chain :
    ¬ AfterRollbackChosenOnChain keepNewest (acceptAfterRollbackUsing keepNewest) :=
  keep_excluded_refutes_chosen_on_chain _ _ keepNewest_keeps_excluded (by decide)
-- The real reconciliation discards that item, and the real acceptance refuses the same offer.
example : acceptAfterRollback countPolicy countLinks onSelectedChain publications selected
    verifiedProvider (suffixOffer afterOtherSuffix) [countKeptShared, countKeptOther] =
    refusedAtSelected := by decide

end Lockness.Tests.Suffix
