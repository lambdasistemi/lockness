import Lockness.Suffix
import Lockness.HistoryProofs

namespace Lockness

-- Inversion: every accepted suffix claim records the steps, in order, and the roots they bound.
theorem acceptSuffix_observations (policy : Policy) (links : HashChainLinks)
    (publications : List Publication) (selectedPoint : Chainpoint) (provider : Provider)
    (suffixes : Suffixes) (kept : KeptItem) (claim : HistoryClaim)
    (success : acceptSuffix policy links publications selectedPoint provider suffixes kept =
      .ok claim) :
    ∃ root session appRoot answer result,
      acceptContextRoot policy publications selectedPoint = .ok root ∧
      acquire selectedPoint provider = .ok session ∧
      verifyLedger policy root session session.ledger = .ok appRoot ∧
      suffixes selectedPoint = some answer ∧
      verifySuffix policy links selectedPoint appRoot kept answer = .ok result ∧
      claim = ⟨selectedPoint, root, policy.query, appRoot, result⟩ := by
  unfold acceptSuffix at success
  split at success
  · cases success
  · rename_i root rooted
    split at success
    · cases success
    · rename_i session acquired
      split at success
      · cases success
      · rename_i appRoot verified
        split at success
        · cases success
        · rename_i answer present
          split at success
          · cases success
          · rename_i result checked
            cases success
            exact ⟨root, session, appRoot, answer, result, rooted, acquired, verified, present,
              checked, rfl⟩

-- The kept state is the fold of the kept history, so folding a relevant suffix from it is folding
-- the kept history followed by that suffix from the initial state, which the semantics reaches.
theorem kept_extension_reached (policy : Policy) (semantics : HistorySemantics)
    (deterministic : FoldDeterministic policy semantics) (kept : KeptItem)
    (reached : KeptReached policy semantics kept) (suffix : List Reconstruction)
    (relevant : ∀ item ∈ suffix, policy.relevant item = true) :
    (∀ item ∈ kept.history ++ suffix, policy.relevant item = true) ∧
    semantics policy.initial (kept.history ++ suffix) (suffix.foldl policy.fold kept.state) := by
  obtain ⟨keptRelevant, keptState⟩ := reached
  have allRelevant : ∀ item ∈ kept.history ++ suffix, policy.relevant item = true := by
    intro item member
    rcases List.mem_append.mp member with inside | inside
    · exact keptRelevant item inside
    · exact relevant item inside
  have rebuilt := deterministic.1 policy.initial kept.history keptRelevant
  have sameKept : kept.state = kept.history.foldl policy.fold policy.initial :=
    deterministic.2 _ _ _ _ keptState rebuilt
  have full := deterministic.1 policy.initial (kept.history ++ suffix) allRelevant
  rw [List.foldl_append, ← sameKept] at full
  exact ⟨allRelevant, full⟩

-- suffix-state. The root comparison is read from verifySuffix inside this proof.
theorem accept_suffix_state_sound : SuffixStateSoundness acceptSuffix := by
  intro policy links publications selectedPoint provider suffixes kept claim ledger honestRoot
    carries honestDatumRoot layout semantics honestHistory premises deterministic resistant
    committed keptReached accepted
  obtain ⟨correspondence, faithful, assetSound, datumSound, provenance⟩ := premises
  obtain ⟨root, session, appRoot, answer, result, rooted, acquired, verified, _, checked, rfl⟩ :=
    acceptSuffix_observations policy links publications selectedPoint provider suffixes kept claim
      accepted
  obtain ⟨honest, entry, member, carried, unique, datum⟩ := history_state_output policy
    publications selectedPoint provider ledger honestRoot carries honestDatumRoot layout root appRoot
    session correspondence faithful assetSound datumSound provenance rooted acquired verified
  obtain ⟨honestState, reached, honestStateRoot⟩ :=
    committed selectedPoint entry member carried appRoot datum
  simp only [verifySuffix, relevantSuffix] at checked
  split at checked
  · split at checked
    · split at checked
      · rename_i rootEqual
        cases checked
        obtain ⟨allRelevant, rebuilt⟩ := kept_extension_reached policy semantics deterministic kept
          keptReached (answer.transactions.filter policy.relevant)
          (fun _ member => List.of_mem_filter member)
        have sameState := resistant _ _ _ _ allRelevant
          (fun _ member => List.of_mem_filter member) rebuilt reached
          (rootEqual.trans honestStateRoot.symm)
        exact ⟨rfl, honest, rfl, entry, honestState, member, carried, unique, datum, reached,
          sameState, honestStateRoot⟩
      · cases checked
    · cases checked
  · cases checked

-- suffix-refusal: whatever the root and the state, a suffix that does not start at the kept item
-- or whose relevant items are not linked from it is refused at the selected point.
theorem verify_suffix_refusal : SuffixRefusal verifySuffix := by
  intro policy links selectedPoint appRoot kept answer mismatch
  simp only [verifySuffix, relevantSuffix]
  rcases mismatch with wrongStart | broken
  · simp [wrongStart]
  · simp only [relevantSuffix] at broken
    by_cases same : answer.start = kept.id <;> simp [same, broken]

-- Where a chain ends: the id of the last item, or the start of an empty list.
def endOf (links : HashChainLinks) : Option Bytes → List Reconstruction → Option Bytes
  | start, [] => start
  | _, item :: rest => endOf links (some (links.itemId item)) rest

theorem endOf_eq (links : HashChainLinks) (start : Option Bytes) (items : List Reconstruction) :
    endOf links start items = (items.getLast?.map links.itemId).or start := by
  induction items generalizing start with
  | nil => simp [endOf]
  | cons item rest ih =>
    rw [endOf, ih]
    cases found : rest.getLast? with
    | none =>
      have : rest = [] := List.getLast?_eq_none_iff.mp found
      subst this
      simp
    | some last => simp [List.getLast?_cons, found]

-- A list is linked from a start when each item names the id before it; lists compose.
theorem linkedFrom_append (links : HashChainLinks) (start : Option Bytes)
    (first second : List Reconstruction) :
    linkedFrom links start (first ++ second) =
      (linkedFrom links start first && linkedFrom links (endOf links start first) second) := by
  induction first generalizing start with
  | nil => simp [linkedFrom, endOf]
  | cons item rest ih =>
    simp only [List.cons_append, linkedFrom, endOf, ih, Bool.and_assoc]

-- Two relevant hash chains from the start whose last items have one id are one list: the last
-- items are one item, so the ids before them agree, and so on back to the start.
theorem linked_unique (policy : Policy) (links : HashChainLinks)
    (binding : ItemIdBinding policy links) :
    ∀ first second : List Reconstruction,
      (∀ item ∈ first, policy.relevant item = true) →
      (∀ item ∈ second, policy.relevant item = true) →
      linkedFrom links none first = true → linkedFrom links none second = true →
      first.getLast?.map links.itemId = second.getLast?.map links.itemId → first = second := by
  intro first
  induction first using List.reverseRecOn with
  | nil =>
    intro second _ _ _ _ same
    cases second using List.reverseRecOn with
    | nil => rfl
    | append_singleton rest last _ => simp at same
  | append_singleton rest last ih =>
    intro second firstRelevant secondRelevant firstLinked secondLinked same
    rcases second.eq_nil_or_concat' with rfl | ⟨rest', last', rfl⟩
    · simp at same
    · simp only [List.getLast?_concat, Option.map_some, Option.some.injEq] at same
      have sameLast : last = last' :=
        binding last last' (firstRelevant last (by simp)) (secondRelevant last' (by simp)) same
      subst sameLast
      rw [linkedFrom_append, Bool.and_eq_true] at firstLinked secondLinked
      obtain ⟨restLinked, lastLinked⟩ := firstLinked
      obtain ⟨rest'Linked, last'Linked⟩ := secondLinked
      simp only [linkedFrom, Bool.and_true, decide_eq_true_eq, endOf_eq, Option.or_none] at lastLinked last'Linked
      have sameEnd : rest.getLast?.map links.itemId = rest'.getLast?.map links.itemId :=
        lastLinked.symm.trans last'Linked
      rw [ih rest' (fun item member => firstRelevant item (by simp [member]))
        (fun item member => secondRelevant item (by simp [member])) restLinked rest'Linked sameEnd]

-- suffix-sequence. The link comparison is read from verifySuffix inside this proof.
theorem accept_suffix_sequence_sound : SuffixSequenceSoundness acceptSuffix := by
  intro policy links publications selectedPoint provider suffixes kept claim ledger honestRoot
    carries honestDatumRoot layout semantics honestHistory premises deterministic resistant
    committed binding honestLinked headCommitted keptReached keptLinked accepted
  have state := accept_suffix_state_sound policy links publications selectedPoint provider
    suffixes kept claim ledger honestRoot carries honestDatumRoot layout semantics honestHistory
    premises deterministic resistant committed keptReached accepted
  refine ⟨state, ?_⟩
  obtain ⟨root, session, appRoot, answer, result, rooted, acquired, verified, _, checked, rfl⟩ :=
    acceptSuffix_observations policy links publications selectedPoint provider suffixes kept claim
      accepted
  obtain ⟨_, _, _, _, honestState, _, _, _, _, reached, sameState, _⟩ := state
  simp only [verifySuffix, relevantSuffix] at checked
  split at checked
  · rename_i startEqual
    split at checked
    · rename_i linked
      split at checked
      · cases checked
        have suffixRelevant : ∀ item ∈ answer.transactions.filter policy.relevant,
            policy.relevant item = true := fun _ member => List.of_mem_filter member
        obtain ⟨allRelevant, rebuilt⟩ := kept_extension_reached policy semantics deterministic
          kept keptReached _ suffixRelevant
        have headFull := headCommitted _ _ allRelevant rebuilt
        have headHonest := headCommitted _ _ (fun _ member => List.of_mem_filter member) reached
        have sameFold : List.foldl policy.fold kept.state
            (List.filter policy.relevant answer.transactions) = honestState := sameState
        rw [sameFold, headHonest] at headFull
        have fullLinked : linkedFrom links none
            (kept.history ++ answer.transactions.filter policy.relevant) = true := by
          rw [linkedFrom_append, keptLinked.1, endOf_eq, Option.or_none, keptLinked.2]
          exact linked
        exact linked_unique policy links binding _ _ allRelevant
          (fun _ member => List.of_mem_filter member) fullLinked (honestLinked selectedPoint)
          headFull.symm
      · cases checked
    · cases checked
  · cases checked

-- cached-item-rollback, reconciliation. The inclusion check is read from newestIncluded inside
-- this proof: a reconciliation that skips it chooses an item whose check fails.
theorem reconcile_kept_cached_rollback : CachedItemRollback reconcileKept := by
  -- Newest-first lists: what newestIncluded returns is the first confirmed item, everything before
  -- it unconfirmed and everything after it kept, and it returns nothing only if none is confirmed.
  have chosenSpec : ∀ (inclusion : Root → Bytes → Bool) (root : Root) (newestFirst : List KeptItem)
      (chosen : KeptItem) (older : List KeptItem),
      newestIncluded inclusion root newestFirst = some (chosen, older) →
      ∃ newer, newestFirst = newer ++ chosen :: older ∧ inclusion root chosen.id = true ∧
        ∀ item ∈ newer, inclusion root item.id = false := by
    intro inclusion root newestFirst
    induction newestFirst with
    | nil => intro chosen older found; simp [newestIncluded] at found
    | cons item rest ih =>
      intro chosen older found
      by_cases confirmed : inclusion root item.id = true
      · simp only [newestIncluded, confirmed, if_true, Option.some.injEq, Prod.mk.injEq] at found
        obtain ⟨rfl, rfl⟩ := found
        exact ⟨[], rfl, confirmed, by simp⟩
      · simp only [newestIncluded, confirmed] at found
        obtain ⟨newer, same, included, unconfirmed⟩ := ih chosen older found
        refine ⟨item :: newer, by simp [same], included, ?_⟩
        intro other member
        rcases List.mem_cons.mp member with rfl | inside
        · simpa using confirmed
        · exact unconfirmed other inside
  have noneSpec : ∀ (inclusion : Root → Bytes → Bool) (root : Root) (newestFirst : List KeptItem),
      newestIncluded inclusion root newestFirst = none ↔
        ∀ item ∈ newestFirst, inclusion root item.id = false := by
    intro inclusion root newestFirst
    induction newestFirst with
    | nil => simp [newestIncluded]
    | cons item rest ih =>
      by_cases confirmed : inclusion root item.id = true
      · simp [newestIncluded, confirmed]
      · simp only [newestIncluded, confirmed, List.mem_cons, forall_eq_or_imp]
        simp [ih]
  have first : ∀ inclusion selectedPoint root kept chosen rest,
      reconcileKept inclusion selectedPoint root kept = (some chosen, rest) →
        ∃ newer, kept = rest ++ newer ∧ rest.getLast? = some chosen ∧
          inclusion root chosen.id = true ∧ ∀ item ∈ newer, inclusion root item.id = false := by
    intro inclusion selectedPoint root kept chosen rest reconciled
    simp only [reconcileKept] at reconciled
    split at reconciled
    · cases reconciled
    · rename_i cutFound
      simp only [Prod.mk.injEq, Option.some.injEq] at reconciled
      obtain ⟨rfl, rfl⟩ := reconciled
      obtain ⟨newerFirst, same, included, unconfirmed⟩ := chosenSpec inclusion root _ _ _ cutFound
      refine ⟨newerFirst.reverse, ?_, by simp, included, ?_⟩
      · have := congrArg List.reverse same
        simpa using this
      · intro item member
        exact unconfirmed item (List.mem_reverse.mp member)
  refine ⟨first, ?_, ?_⟩
  · intro inclusion selectedPoint root kept
    have noneIff := noneSpec inclusion root kept.reverse
    simp only [reconcileKept]
    cases found : newestIncluded inclusion root kept.reverse with
    | none =>
      exact ⟨fun _ item member => noneIff.mp found item (List.mem_reverse.mpr member),
        fun _ => rfl⟩
    | some chosen =>
      exact ⟨fun impossible => (by simp at impossible),
        fun unconfirmed => absurd (noneIff.mpr fun item member =>
          unconfirmed item (List.mem_reverse.mp member)) (by simp [found])⟩
  · intro policy links inclusion honestRoot honestHistory selectedPoint kept chosen rest sound
      reconciled
    obtain ⟨_, _, _, included, _⟩ := first inclusion selectedPoint (honestRoot selectedPoint) kept
      chosen rest reconciled
    exact sound chosen.id included

-- Inversion: the claim after rollback is acceptSuffix's from the chosen item, under the root
-- accepted in context and the reconciliation against that root.
theorem acceptAfterRollback_observations (policy : Policy) (links : HashChainLinks)
    (inclusion : Root → Bytes → Bool) (publications : List Publication)
    (selectedPoint : Chainpoint) (provider : Provider) (suffixes : Suffixes)
    (kept : List KeptItem) (claim : HistoryClaim)
    (success : acceptAfterRollback policy links inclusion publications selectedPoint provider
      suffixes kept = .ok claim) :
    ∃ root chosen rest, acceptContextRoot policy publications selectedPoint = .ok root ∧
      reconcileKept inclusion selectedPoint root kept = (some chosen, rest) ∧
      acceptSuffix policy links publications selectedPoint provider suffixes chosen = .ok claim := by
  unfold acceptAfterRollback at success
  split at success
  · cases success
  · rename_i root rooted
    cases reconciled : reconcileKept inclusion selectedPoint root kept with
    | mk first rest =>
      rw [reconciled] at success
      cases first with
      | none => cases success
      | some chosen => exact ⟨root, chosen, rest, rooted, reconciled, success⟩

-- A successful suffix check keeps the kept history and the filtered suffix, and folds the suffix
-- from the kept state.
theorem verifySuffix_ok_shape (policy : Policy) (links : HashChainLinks)
    (selectedPoint : Chainpoint) (appRoot : Root) (kept : KeptItem) (answer : SuffixAnswer)
    (result : HistoryResult)
    (success : verifySuffix policy links selectedPoint appRoot kept answer = .ok result) :
    result.transactions = kept.history ++ answer.transactions.filter policy.relevant ∧
      result.state = (answer.transactions.filter policy.relevant).foldl policy.fold kept.state := by
  simp only [verifySuffix, relevantSuffix] at success
  split at success
  · split at success
    · split at success
      · cases success
        exact ⟨rfl, rfl⟩
      · cases success
    · cases success
  · cases success

-- cached-item-rollback, acceptance. The chosen item and its check come from the reconciliation
-- against the root acceptance returned; the fold starts from the chosen item's state.
theorem accept_after_rollback_uses_chosen :
    AfterRollbackUsesChosen reconcileKept acceptAfterRollback := by
  intro policy links inclusion publications selectedPoint provider suffixes kept claim accepted
  obtain ⟨root, chosen, rest, rooted, reconciled, suffixAccepted⟩ :=
    acceptAfterRollback_observations policy links inclusion publications selectedPoint provider
      suffixes kept claim accepted
  obtain ⟨root', session, appRoot, answer, result, rooted', _, _, offered, checked, rfl⟩ :=
    acceptSuffix_observations policy links publications selectedPoint provider suffixes chosen
      claim suffixAccepted
  have sameRoot : root' = root := Except.ok.inj (rooted'.symm.trans rooted)
  subst sameRoot
  obtain ⟨_, _, _, included, _⟩ := reconcile_kept_cached_rollback.1 inclusion selectedPoint root'
    kept chosen rest reconciled
  obtain ⟨transactions, state⟩ := verifySuffix_ok_shape policy links selectedPoint appRoot chosen
    answer result checked
  exact ⟨chosen, rest, answer, root', rooted', rfl, reconciled, included, offered, transactions,
    state⟩

-- cached-item-rollback, canonical item: the root the check was applied to is the honest root, so
-- a sound check puts the chosen id on the honest relevant history.
theorem accept_after_rollback_chosen_on_chain :
    AfterRollbackChosenOnChain reconcileKept acceptAfterRollback := by
  intro policy links inclusion publications selectedPoint provider suffixes kept claim honestRoot
    honestHistory correspondence sound accepted
  obtain ⟨chosen, rest, suffix, root, rooted, _, reconciled, included, _⟩ :=
    accept_after_rollback_uses_chosen policy links inclusion publications selectedPoint provider
      suffixes kept claim accepted
  have honest : root = honestRoot selectedPoint :=
    acceptRoot_honest policy publications selectedPoint root honestRoot
      (acceptContextRoot_in_context policy publications selectedPoint root rooted).1
      correspondence
  rw [honest] at reconciled included
  exact ⟨chosen, rest, reconciled, sound chosen.id included⟩

-- cached-item-rollback, on top of suffix-sequence: the chosen item is one of the kept items, so
-- its reach and links hold, and acceptance after rollback is acceptSuffix from it.
theorem accept_after_rollback_sequence_sound : AfterRollbackSequenceSound acceptAfterRollback := by
  intro policy links inclusion publications selectedPoint provider suffixes kept claim ledger
    honestRoot carries honestDatumRoot layout semantics honestHistory premises deterministic
    resistant committed binding honestLinked headCommitted keptItems accepted
  obtain ⟨root, chosen, rest, _, reconciled, suffixAccepted⟩ :=
    acceptAfterRollback_observations policy links inclusion publications selectedPoint provider
      suffixes kept claim accepted
  obtain ⟨newer, same, last, _, _⟩ := reconcile_kept_cached_rollback.1 inclusion selectedPoint root
    kept chosen rest reconciled
  have member : chosen ∈ kept := by
    rw [same]
    exact List.mem_append_left _ (List.mem_of_getLast? last)
  obtain ⟨keptReached, keptLinked⟩ := keptItems chosen member
  exact accept_suffix_sequence_sound policy links publications selectedPoint provider suffixes
    chosen claim ledger honestRoot carries honestDatumRoot layout semantics honestHistory premises
    deterministic resistant committed binding honestLinked headCommitted keptReached keptLinked
    suffixAccepted

end Lockness
