import Lockness.Counterexamples.SuffixFixtures

namespace Lockness.Counterexamples.SuffixExamples
open AppExamples LedgerExamples VerdictExamples CompletenessExamples HistoryExamples

abbrev SuffixCheck :=
  Policy → HashChainLinks → Chainpoint → Root → KeptItem → SuffixAnswer →
    Except Refusal HistoryResult

-- The acceptance composition with its suffix check as a parameter. Only the counterexamples use
-- it; Tests.Suffix proves that with verifySuffix it is acceptSuffix.
def acceptSuffixUsing (check : SuffixCheck) : SuffixOperation :=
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
            match check policy links selectedPoint appRoot kept answer with
            | .error refusal => .error refusal
            | .ok result =>
              .ok { point := selectedPoint, ledgerRoot := root, query := policy.query,
                    appRoot := appRoot, result := result }

-- The link check removed: the start and the root are still compared.
def verifySuffixWithoutLinks : SuffixCheck :=
  fun policy _links selectedPoint appRoot kept answer =>
    let suffix := relevantSuffix policy answer
    let state := suffix.foldl policy.fold kept.state
    if answer.start = kept.id then
      if policy.historyRoot state = appRoot then .ok ⟨kept.history ++ suffix, state⟩
      else .error (.evidenceFailure selectedPoint)
    else .error (.evidenceFailure selectedPoint)

-- The root check removed, and the start check removed: the other two checks stand.
def verifySuffixWithoutRoot : SuffixCheck :=
  fun policy links selectedPoint _appRoot kept answer =>
    let suffix := relevantSuffix policy answer
    if answer.start = kept.id then
      if linkedFrom links (some kept.id) suffix = true then
        .ok ⟨kept.history ++ suffix, suffix.foldl policy.fold kept.state⟩
      else .error (.evidenceFailure selectedPoint)
    else .error (.evidenceFailure selectedPoint)

def verifySuffixWithoutStart : SuffixCheck :=
  fun policy links selectedPoint appRoot kept answer =>
    let suffix := relevantSuffix policy answer
    let state := suffix.foldl policy.fold kept.state
    if linkedFrom links (some kept.id) suffix = true then
      if policy.historyRoot state = appRoot then .ok ⟨kept.history ++ suffix, state⟩
      else .error (.evidenceFailure selectedPoint)
    else .error (.evidenceFailure selectedPoint)

-- The reconciliation that keeps the newest item whatever the inclusion check says, and the
-- acceptance composition with its reconciliation as a parameter.
def keepNewest : Reconciliation := fun _ _ _ kept => (kept.getLast?, kept)

def acceptAfterRollbackUsing (reconcile : Reconciliation) : AfterRollbackOperation :=
  fun policy links inclusion publications selectedPoint provider suffixes kept =>
    match acceptContextRoot policy publications selectedPoint with
    | .error refusal => .error refusal
    | .ok root =>
      match (reconcile inclusion selectedPoint root kept).1 with
      | none => .error (.evidenceFailure selectedPoint)
      | some chosen => acceptSuffix policy links publications selectedPoint provider suffixes chosen

-- What an operation accepting each witness claims, from honest semantics over the claimed items.
def otherBranch : List Reconstruction := [sharedItem, otherFirst, otherSecond]
def skippedBranch : List Reconstruction := [sharedItem, selectedSecond]

-- Other branch: the count state commits to no item, so a suffix of the other branch, linked from
-- the shared item, rebuilds the honest root, and the accepted sequence is not the honest one.
theorem other_branch_refutes_sequence (operation : SuffixOperation)
    (accepted : operation countPolicy countLinks publications selected verifiedProvider
      (suffixOffer otherSuffix) countKeptShared = .ok (countClaim otherBranch)) :
    ¬ SuffixSequenceSoundnessUnder (fun _ _ _ => True) operation := by
  intro sound
  obtain ⟨acceptance, deterministic, resistant, committed, binding, linked, _⟩ := count_premises
  obtain ⟨reached, linkedKept⟩ := count_kept_reached_linked countKeptShared (by simp)
  obtain ⟨_, transactions⟩ := sound countPolicy countLinks publications selected verifiedProvider
    (suffixOffer otherSuffix) countKeptShared _ (ledgerFor false) honestRoot carries
    honestDatumRoot layout countSemantics treeHistory acceptance deterministic resistant committed
    binding linked trivial reached linkedKept accepted
  exact absurd transactions (by decide)

-- Unlinked: the link check removed, a suffix that skips an honest item and ends at the honest
-- head rebuilds the honest root, with every premise of the sequence guarantee held.
theorem skipped_item_refutes_sequence (operation : SuffixOperation)
    (accepted : operation lastPolicy lastLinks publications selected verifiedProvider
      (suffixOffer skippingSuffix) lastKeptShared = .ok (lastClaim skippedBranch)) :
    ¬ SuffixSequenceSoundness operation := by
  intro sound
  obtain ⟨acceptance, deterministic, resistant, committed, binding, linked, head⟩ :=
    last_premises
  obtain ⟨reached, linkedKept⟩ := last_kept_reached_linked lastKeptShared (by simp)
  obtain ⟨_, transactions⟩ := sound lastPolicy lastLinks publications selected verifiedProvider
    (suffixOffer skippingSuffix) lastKeptShared _ (ledgerFor false) honestRoot carries
    honestDatumRoot layout lastSemantics treeHistory acceptance deterministic resistant committed
    binding linked head reached linkedKept accepted
  exact absurd transactions (by decide)

-- The root check removed: a correctly started, linked suffix of the other branch is accepted
-- with a state that is not the honest one.
theorem wrong_root_refutes_state_soundness (operation : SuffixOperation)
    (accepted : operation lastPolicy lastLinks publications selected verifiedProvider
      (suffixOffer otherSuffix) lastKeptShared = .ok (lastClaim otherBranch)) :
    ¬ SuffixStateSoundness operation := by
  intro sound
  obtain ⟨acceptance, deterministic, resistant, committed, _⟩ := last_premises
  obtain ⟨reached, _⟩ := last_kept_reached_linked lastKeptShared (by simp)
  obtain ⟨_, _, _, _, honestState, _, _, _, _, honestReached, sameState, _⟩ :=
    sound lastPolicy lastLinks publications selected verifiedProvider (suffixOffer otherSuffix)
      lastKeptShared _ (ledgerFor false) honestRoot carries honestDatumRoot layout lastSemantics
      treeHistory acceptance deterministic resistant committed reached accepted
  have honest : honestState = [4] := honestReached
  rw [honest] at sameState
  exact absurd sameState (by decide)

-- The start check removed: a suffix that names another start, linked from the kept item and
-- rebuilding the honest root, is accepted.
theorem misstarted_accepted_refutes_refusal (check : SuffixCheck) (result : HistoryResult)
    (accepted : check lastPolicy lastLinks selected honestAppRoot lastKeptShared misstartedSuffix =
      .ok result) :
    ¬ SuffixRefusal check := by
  intro refusal
  have refused := refusal lastPolicy lastLinks selected honestAppRoot lastKeptShared
    misstartedSuffix (Or.inl (by decide))
  rw [accepted] at refused
  cases refused

-- The kept newest item whose inclusion fails: a reconciliation that keeps it, and the suffix after
-- it, folded under a state that commits to no item, is accepted. `keeps` says the reconciliation
-- chooses that item and keeps the whole list, whatever the root: keepNewest does by definition, and
-- production does once its inclusion check is removed.
def KeepsExcluded (reconcile : Reconciliation) : Prop :=
  ∀ root, reconcile onSelectedChain selected root [countKeptShared, countKeptOther] =
    (some countKeptOther, [countKeptShared, countKeptOther])

theorem keepNewest_keeps_excluded : KeepsExcluded keepNewest := fun _ => rfl

theorem keep_excluded_refutes_reconciliation (reconcile : Reconciliation)
    (keeps : KeepsExcluded reconcile) : ¬ CachedItemRollback reconcile := by
  intro ⟨newest, _⟩
  obtain ⟨newer, _, _, included, _⟩ := newest onSelectedChain selected (honestRoot selected)
    [countKeptShared, countKeptOther] countKeptOther [countKeptShared, countKeptOther]
    (keeps _)
  exact absurd included (by decide)

theorem keep_excluded_refutes_rollback (reconcile : Reconciliation) (operation : AfterRollbackOperation)
    (keeps : KeepsExcluded reconcile)
    (accepted : operation countPolicy countLinks onSelectedChain publications selected
      verifiedProvider (suffixOffer afterOtherSuffix) [countKeptShared, countKeptOther] =
      .ok (countClaim otherBranch)) :
    ¬ AfterRollbackUsesChosen reconcile operation := by
  intro uses
  obtain ⟨chosen, rest, suffix, root, _, _, reconciled, included, _⟩ := uses countPolicy
    countLinks onSelectedChain publications selected verifiedProvider
    (suffixOffer afterOtherSuffix) [countKeptShared, countKeptOther] _ accepted
  rw [keeps root] at reconciled
  simp only [Prod.mk.injEq, Option.some.injEq] at reconciled
  obtain ⟨rfl, _⟩ := reconciled
  have notOnChain : countKeptOther.id ∉
      ((treeHistory lastPolicy.query selected).filter treeRelevant).map treeId := by decide
  simp [onSelectedChain, notOnChain] at included

-- The same item is not on the honest relevant history, whatever the root.
theorem keep_excluded_refutes_chosen_on_chain (reconcile : Reconciliation)
    (operation : AfterRollbackOperation) (keeps : KeepsExcluded reconcile)
    (accepted : operation countPolicy countLinks onSelectedChain publications selected
      verifiedProvider (suffixOffer afterOtherSuffix) [countKeptShared, countKeptOther] =
      .ok (countClaim otherBranch)) :
    ¬ AfterRollbackChosenOnChain reconcile operation := by
  intro onChain
  obtain ⟨chosen, rest, reconciled, item, member, same⟩ := onChain countPolicy countLinks
    onSelectedChain publications selected verifiedProvider (suffixOffer afterOtherSuffix)
    [countKeptShared, countKeptOther] _ honestRoot treeHistory
    (AppExamples.fixture_correspondence false finalQuery)
    (on_chain_sound countPolicy countLinks rfl rfl) accepted
  rw [keeps (honestRoot selected)] at reconciled
  simp only [Prod.mk.injEq, Option.some.injEq] at reconciled
  obtain ⟨rfl, _⟩ := reconciled
  have : treeId item = [3] := same
  have inside : item = sharedItem ∨ item = selectedFirst ∨ item = selectedSecond := by
    simpa [treeHistory] using (List.mem_filter.mp member).1
  rcases inside with rfl | rfl | rfl <;> exact absurd this (by decide)

end Lockness.Counterexamples.SuffixExamples
