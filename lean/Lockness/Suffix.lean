import Lockness.History

namespace Lockness

-- The history after an item the terminal already holds: the id of the item the provider started
-- after, and the transactions that follow it in the provider's order.
structure SuffixAnswer where
  start : Bytes
  transactions : List Reconstruction
  deriving DecidableEq, Repr

-- An item the terminal kept: the id of the last relevant item accepted, the relevant history
-- accepted up to it, and the state it rebuilt there.
structure KeptItem where
  id : Bytes
  history : List Reconstruction
  state : HistoryState
  deriving DecidableEq, Repr

-- How a history item names itself and its predecessor, and which item a reached state commits to.
-- A separate argument: the policy is not extended.
structure HashChainLinks where
  itemId : Reconstruction → Bytes
  predecessor : Reconstruction → Option Bytes
  headId : HistoryState → Option Bytes

abbrev Suffixes := Chainpoint → Option SuffixAnswer

-- Each item's predecessor is the start, then the id of the item before it.
def linkedFrom (links : HashChainLinks) : Option Bytes → List Reconstruction → Bool
  | _, [] => true
  | start, item :: rest =>
    decide (links.predecessor item = start) && linkedFrom links (some (links.itemId item)) rest

-- Selection reads one item at a time under the fixed policy, keeping order and multiplicity.
def relevantSuffix (policy : Policy) (answer : SuffixAnswer) : List Reconstruction :=
  answer.transactions.filter policy.relevant

-- The checking root is an argument here; only acceptSuffix gives it provenance.
def verifySuffix (policy : Policy) (links : HashChainLinks) (selectedPoint : Chainpoint)
    (appRoot : Root) (kept : KeptItem) (answer : SuffixAnswer) : Except Refusal HistoryResult :=
  let suffix := relevantSuffix policy answer
  let state := suffix.foldl policy.fold kept.state
  let refused : Except Refusal HistoryResult := .error (.evidenceFailure selectedPoint)
  if answer.start = kept.id then
    if linkedFrom links (some kept.id) suffix = true then
      if policy.historyRoot state = appRoot then .ok ⟨kept.history ++ suffix, state⟩ else refused
    else refused
  else refused

abbrev SuffixOperation :=
  Policy → HashChainLinks → List Publication → Chainpoint → Provider → Suffixes → KeptItem →
    Except Refusal HistoryClaim

-- The frozen order of acceptHistory, then the suffix offered for the selected point.
def acceptSuffix : SuffixOperation :=
  fun policy links publications selectedPoint provider suffixes kept =>
    match acceptContextRoot policy publications selectedPoint with
    | .error refusal => .error refusal
    | .ok root =>
      match acquire selectedPoint provider with
      | .error refusal => .error refusal
      | .ok session =>
        match verifyLedger policy root session session.ledger with
        | .error refusal => .error refusal
        | .ok appRoot =>
          match suffixes selectedPoint with
          | none => .error (.evidenceFailure selectedPoint)
          | some answer =>
            match verifySuffix policy links selectedPoint appRoot kept answer with
            | .error refusal => .error refusal
            | .ok result =>
              .ok { point := selectedPoint, ledgerRoot := root, query := policy.query,
                    appRoot := appRoot, result := result }

-- Newest first: the first kept item whose inclusion is confirmed, and the items older than it.
def newestIncluded (inclusion : Root → Bytes → Bool) (root : Root) :
    List KeptItem → Option (KeptItem × List KeptItem)
  | [] => none
  | item :: older =>
    if inclusion root item.id = true then some (item, older) else newestIncluded inclusion root older

abbrev Reconciliation :=
  (Root → Bytes → Bool) → Chainpoint → Root → List KeptItem → Option KeptItem × List KeptItem

-- Kept items are oldest first. The newest confirmed item is chosen and every newer one is dropped.
def reconcileKept : Reconciliation :=
  fun inclusion _ root kept =>
    match newestIncluded inclusion root kept.reverse with
    | none => (none, [])
    | some (chosen, older) => (some chosen, older.reverse ++ [chosen])

abbrev AfterRollbackOperation :=
  Policy → HashChainLinks → (Root → Bytes → Bool) → List Publication → Chainpoint → Provider →
    Suffixes → List KeptItem → Except Refusal HistoryClaim

-- Reconcile the kept items against the root accepted in context, then fold from the chosen one.
def acceptAfterRollback : AfterRollbackOperation :=
  fun policy links inclusion publications selectedPoint provider suffixes kept =>
    match acceptContextRoot policy publications selectedPoint with
    | .error refusal => .error refusal
    | .ok root =>
      match (reconcileKept inclusion selectedPoint root kept).1 with
      | none => .error (.evidenceFailure selectedPoint)
      | some chosen => acceptSuffix policy links publications selectedPoint provider suffixes chosen

-- The kept history is the relevant history up to the kept item, and the kept state is reached.
def KeptReached (policy : Policy) (semantics : HistorySemantics) (kept : KeptItem) : Prop :=
  (∀ item ∈ kept.history, policy.relevant item = true) ∧
    semantics policy.initial kept.history kept.state

-- The kept history is a hash chain from the start, and the kept id names its last item.
def KeptLinked (links : HashChainLinks) (kept : KeptItem) : Prop :=
  linkedFrom links none kept.history = true ∧ kept.history.getLast?.map links.itemId = some kept.id

-- Ids bind items: relevant items with one id are one item.
def ItemIdBinding (policy : Policy) (links : HashChainLinks) : Prop :=
  ∀ first second, policy.relevant first = true → policy.relevant second = true →
    links.itemId first = links.itemId second → first = second

-- The honest relevant history at every point is a hash chain from the start.
def HonestLinked (policy : Policy) (links : HashChainLinks)
    (honestHistory : AppQuery → Chainpoint → List Reconstruction) : Prop :=
  ∀ point, linkedFrom links none ((honestHistory policy.query point).filter policy.relevant) = true

-- A state reached from a relevant history commits to the id of its last item.
def HeadCommitted (policy : Policy) (semantics : HistorySemantics) (links : HashChainLinks) : Prop :=
  ∀ items state, (∀ item ∈ items, policy.relevant item = true) →
    semantics policy.initial items state → links.headId state = items.getLast?.map links.itemId

-- The premises every acceptance guarantee shares: the root, the encoding, the observations and
-- one provenance route for the state output.
def AcceptancePremises (policy : Policy) (publications : List Publication) (ledger : Ledger)
    (honestRoot : Chainpoint → Root) (carries : TxOut → Asset → Prop)
    (honestDatumRoot : Schema → TxOut → Option Root) (layout : KeyLayout) : Prop :=
  HonestRootCorrespondence policy publications honestRoot ∧
    ObjectEncodingFaithful policy ∧ AssetObservationSound policy carries ∧
    DatumObservationSound policy honestDatumRoot ∧
    ((WitnessSound policy ledger honestRoot ∧ OneShot ledger policy.asset carries) ∨
      (CompletenessSound policy ledger honestRoot layout ∧ AssetKeyLayout policy carries layout ∧
        policy.requireCompleteness = true))

-- What an accepted claim says about the state: the honest ledger root, the unique state output
-- and the honest state, which the claim's state equals.
def HonestStateClaim (policy : Policy) (selectedPoint : Chainpoint) (claim : HistoryClaim)
    (ledger : Ledger) (honestRoot : Chainpoint → Root) (carries : TxOut → Asset → Prop)
    (honestDatumRoot : Schema → TxOut → Option Root) (semantics : HistorySemantics)
    (honestHistory : AppQuery → Chainpoint → List Reconstruction) : Prop :=
  claim.point = selectedPoint ∧ claim.ledgerRoot = honestRoot selectedPoint ∧
    claim.query = policy.query ∧
    ∃ entry honestState, entry ∈ ledger selectedPoint ∧ carries entry.2 policy.asset ∧
      (∀ other ∈ ledger selectedPoint, carries other.2 policy.asset → other = entry) ∧
      honestDatumRoot policy.schema entry.2 = some claim.appRoot ∧
      semantics policy.initial
        ((honestHistory policy.query selectedPoint).filter policy.relevant) honestState ∧
      claim.result.state = honestState ∧ policy.historyRoot honestState = claim.appRoot

-- suffix-state: the kept state is reached from the initial state over some relevant history, and
-- an accepted suffix rebuilds the honest state. No link premise is used.
def SuffixStateSoundness (operation : SuffixOperation) : Prop :=
  ∀ (policy : Policy) (links : HashChainLinks) (publications : List Publication)
    (selectedPoint : Chainpoint) (provider : Provider) (suffixes : Suffixes) (kept : KeptItem)
    (claim : HistoryClaim) (ledger : Ledger) (honestRoot : Chainpoint → Root)
    (carries : TxOut → Asset → Prop) (honestDatumRoot : Schema → TxOut → Option Root)
    (layout : KeyLayout) (semantics : HistorySemantics)
    (honestHistory : AppQuery → Chainpoint → List Reconstruction),
    AcceptancePremises policy publications ledger honestRoot carries honestDatumRoot layout →
    FoldDeterministic policy semantics → StateRootCollisionResistant policy semantics →
    HistoryCommitted policy ledger carries honestDatumRoot semantics honestHistory →
    KeptReached policy semantics kept →
    operation policy links publications selectedPoint provider suffixes kept = .ok claim →
    HonestStateClaim policy selectedPoint claim ledger honestRoot carries honestDatumRoot semantics
      honestHistory

-- suffix-sequence, with the head premise a parameter so that its removal can be refuted.
def SuffixSequenceSoundnessUnder
    (headPremise : Policy → HistorySemantics → HashChainLinks → Prop)
    (operation : SuffixOperation) : Prop :=
  ∀ (policy : Policy) (links : HashChainLinks) (publications : List Publication)
    (selectedPoint : Chainpoint) (provider : Provider) (suffixes : Suffixes) (kept : KeptItem)
    (claim : HistoryClaim) (ledger : Ledger) (honestRoot : Chainpoint → Root)
    (carries : TxOut → Asset → Prop) (honestDatumRoot : Schema → TxOut → Option Root)
    (layout : KeyLayout) (semantics : HistorySemantics)
    (honestHistory : AppQuery → Chainpoint → List Reconstruction),
    AcceptancePremises policy publications ledger honestRoot carries honestDatumRoot layout →
    FoldDeterministic policy semantics → StateRootCollisionResistant policy semantics →
    HistoryCommitted policy ledger carries honestDatumRoot semantics honestHistory →
    ItemIdBinding policy links → HonestLinked policy links honestHistory →
    headPremise policy semantics links →
    KeptReached policy semantics kept → KeptLinked links kept →
    operation policy links publications selectedPoint provider suffixes kept = .ok claim →
    HonestStateClaim policy selectedPoint claim ledger honestRoot carries honestDatumRoot semantics
      honestHistory ∧
    claim.result.transactions = (honestHistory policy.query selectedPoint).filter policy.relevant

-- suffix-sequence: the kept history followed by an accepted suffix is the honest relevant history.
def SuffixSequenceSoundness (operation : SuffixOperation) : Prop :=
  SuffixSequenceSoundnessUnder HeadCommitted operation

-- suffix-refusal: a suffix that does not start at the kept item, or whose relevant items are not
-- linked from it, is refused at the selected point, whatever the root and the state.
def SuffixRefusal
    (verify : Policy → HashChainLinks → Chainpoint → Root → KeptItem → SuffixAnswer →
      Except Refusal HistoryResult) : Prop :=
  ∀ policy links selectedPoint appRoot kept answer,
    (answer.start ≠ kept.id ∨ linkedFrom links (some kept.id) (relevantSuffix policy answer) = false) →
    verify policy links selectedPoint appRoot kept answer = .error (.evidenceFailure selectedPoint)

-- The inclusion check, applied at the honest root, confirms only items of the honest relevant
-- history at the selected point.
def InclusionSound (policy : Policy) (links : HashChainLinks) (inclusion : Root → Bytes → Bool)
    (honestRoot : Chainpoint → Root)
    (honestHistory : AppQuery → Chainpoint → List Reconstruction) (selectedPoint : Chainpoint) :
    Prop :=
  ∀ id, inclusion (honestRoot selectedPoint) id = true →
    ∃ item ∈ (honestHistory policy.query selectedPoint).filter policy.relevant,
      links.itemId item = id

-- cached-item-rollback, reconciliation: the chosen item is the newest confirmed one, the result
-- is the kept list cut after it, and nothing is chosen only when no item is confirmed. Under a
-- sound inclusion check the chosen id is on the honest relevant history.
def CachedItemRollback (reconcile : Reconciliation) : Prop :=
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
        links.itemId item = chosen.id

-- cached-item-rollback, acceptance: the accepted claim is built from the chosen item, whose
-- inclusion check passed against the root accepted in context, and the suffix offered; no other
-- kept item's state enters the fold.
def AfterRollbackUsesChosen (reconcile : Reconciliation) (operation : AfterRollbackOperation) :
    Prop :=
  ∀ policy links inclusion publications selectedPoint provider suffixes kept claim,
    operation policy links inclusion publications selectedPoint provider suffixes kept = .ok claim →
    ∃ chosen rest suffix root,
      acceptContextRoot policy publications selectedPoint = .ok root ∧ claim.ledgerRoot = root ∧
      reconcile inclusion selectedPoint root kept = (some chosen, rest) ∧
      inclusion root chosen.id = true ∧
      suffixes selectedPoint = some suffix ∧
      claim.result.transactions = chosen.history ++ suffix.transactions.filter policy.relevant ∧
      claim.result.state = (suffix.transactions.filter policy.relevant).foldl policy.fold chosen.state

-- cached-item-rollback, canonical item: under a sound inclusion check and the root
-- correspondence, the chosen item is an item of the honest relevant history at the selected point.
def AfterRollbackChosenOnChain (reconcile : Reconciliation) (operation : AfterRollbackOperation) :
    Prop :=
  ∀ policy links inclusion publications selectedPoint provider suffixes kept claim honestRoot
    honestHistory,
    HonestRootCorrespondence policy publications honestRoot →
    InclusionSound policy links inclusion honestRoot honestHistory selectedPoint →
    operation policy links inclusion publications selectedPoint provider suffixes kept = .ok claim →
    ∃ chosen rest, reconcile inclusion selectedPoint (honestRoot selectedPoint) kept =
        (some chosen, rest) ∧
      ∃ item ∈ (honestHistory policy.query selectedPoint).filter policy.relevant,
        links.itemId item = chosen.id

-- cached-item-rollback, on top of suffix-sequence: with its premises and every kept item reached
-- and linked, an accepted claim after rollback is the honest relevant history.
def AfterRollbackSequenceSound (operation : AfterRollbackOperation) : Prop :=
  ∀ (policy : Policy) (links : HashChainLinks) (inclusion : Root → Bytes → Bool)
    (publications : List Publication) (selectedPoint : Chainpoint) (provider : Provider)
    (suffixes : Suffixes) (kept : List KeptItem) (claim : HistoryClaim) (ledger : Ledger)
    (honestRoot : Chainpoint → Root) (carries : TxOut → Asset → Prop)
    (honestDatumRoot : Schema → TxOut → Option Root) (layout : KeyLayout)
    (semantics : HistorySemantics) (honestHistory : AppQuery → Chainpoint → List Reconstruction),
    AcceptancePremises policy publications ledger honestRoot carries honestDatumRoot layout →
    FoldDeterministic policy semantics → StateRootCollisionResistant policy semantics →
    HistoryCommitted policy ledger carries honestDatumRoot semantics honestHistory →
    ItemIdBinding policy links → HonestLinked policy links honestHistory →
    HeadCommitted policy semantics links →
    (∀ item ∈ kept, KeptReached policy semantics item ∧ KeptLinked links item) →
    operation policy links inclusion publications selectedPoint provider suffixes kept = .ok claim →
    HonestStateClaim policy selectedPoint claim ledger honestRoot carries honestDatumRoot semantics
      honestHistory ∧
    claim.result.transactions = (honestHistory policy.query selectedPoint).filter policy.relevant

end Lockness
