import Lockness.Lineage

namespace Lockness

-- An effective output exists only on the branch its index selects: an index inside the outputs
-- belongs to the ordinary branch, the index just after them to the collateral return.
theorem effective_output_branch {body : TxBody} {flag : Bool} {k : Nat} {output : TxOut}
    (found : body.effectiveOutput flag k = some output) :
    flag = decide (k < body.outputs.length) := by
  unfold TxBody.effectiveOutput at found
  cases flag
  · simp only [Bool.false_eq_true, ↓reduceIte] at found
    split at found
    · simp_all
    · simp at found
  · simp only [↓reduceIte] at found
    simpa using (List.getElem?_eq_some_iff.mp found).1

-- The transactions a walk passed through, newest first: each with its position in the honest chain,
-- its bytes and the flag the provider served for its id. The walk stops at a valid transaction that
-- mints the token, and every other step follows one effective input that names a carrying output
-- of an earlier transaction.
inductive Trail (scheme : LineageScheme) (honest : List (Bytes × Bool)) (served : Bytes → Option Bool) :
    Nat → Bytes → Bool → Nat → List (Nat × Bytes) → Prop
  | mint {p bytes k body} : HonestAt scheme honest p bytes true body → body.mintsToken = true →
      served (scheme.txHash bytes) = some true →
      (∃ output, body.effectiveOutput true k = some output ∧ scheme.carries output = true) →
      Trail scheme honest served p bytes true k [(p, bytes)]
  | step {p bytes flag k body ref q earlier flag' source L} :
      HonestAt scheme honest p bytes flag body → ¬ (flag = true ∧ body.mintsToken = true) →
      served (scheme.txHash bytes) = some flag →
      (∃ output, body.effectiveOutput flag k = some output ∧ scheme.carries output = true) →
      ref ∈ body.effectiveInputs flag → q < p → HonestAt scheme honest q earlier flag' source →
      scheme.txHash earlier = ref.txId →
      (∃ output, source.effectiveOutput flag' ref.index = some output ∧
        scheme.carries output = true) →
      Trail scheme honest served q earlier flag' ref.index L →
      Trail scheme honest served p bytes flag k ((p, bytes) :: L)

-- The entry u spends a carrying output of the entry e.
def SpendsCarry (scheme : LineageScheme) (honest : List (Bytes × Bool)) (u e : Nat × Bytes) : Prop :=
  ∃ flagU bodyU ref flagE source output, HonestAt scheme honest u.1 u.2 flagU bodyU ∧
    ref ∈ bodyU.effectiveInputs flagU ∧ HonestAt scheme honest e.1 e.2 flagE source ∧
    scheme.txHash e.2 = ref.txId ∧ source.effectiveOutput flagE ref.index = some output ∧
    scheme.carries output = true

-- Every transaction of a trail is a honest one with a carrying effective output, served under its
-- honest flag.
theorem trail_relevant {scheme honest served p bytes flag k L}
    (trail : Trail scheme honest served p bytes flag k L) :
    ∀ e ∈ L, ∃ flag body, HonestAt scheme honest e.1 e.2 flag body ∧
      served (scheme.txHash e.2) = some flag ∧
      ∃ k output, body.effectiveOutput flag k = some output ∧ scheme.carries output = true := by
  induction trail with
  | mint valid _ servedFlag carrying =>
    rintro e member
    obtain ⟨output, found, carries⟩ := carrying
    obtain rfl := List.mem_singleton.mp member
    exact ⟨_, _, valid, servedFlag, _, output, found, carries⟩
  | step valid _ servedFlag carrying _ _ _ _ _ _ ih =>
    rintro e member
    obtain ⟨output, found, carries⟩ := carrying
    rcases List.mem_cons.mp member with rfl | member
    · exact ⟨_, _, valid, servedFlag, _, output, found, carries⟩
    · exact ih e member

-- Positions only decrease along a trail.
theorem trail_positions {scheme honest served p bytes flag k L}
    (trail : Trail scheme honest served p bytes flag k L) : ∀ e ∈ L, e.1 ≤ p := by
  induction trail with
  | mint =>
    rintro e member
    obtain rfl := List.mem_singleton.mp member
    exact Nat.le_refl _
  | step _ _ _ _ _ less _ _ _ _ ih =>
    rintro e member
    rcases List.mem_cons.mp member with rfl | member
    · exact Nat.le_refl _
    · exact Nat.le_trans (ih e member) (Nat.le_of_lt less)

-- Every transaction of a trail but the first is spent by an earlier one of the trail, through a
-- carrying output.
theorem trail_spends {scheme honest served p bytes flag k L}
    (trail : Trail scheme honest served p bytes flag k L) :
    ∀ e ∈ L, e = (p, bytes) ∨ ∃ u ∈ L, SpendsCarry scheme honest u e := by
  induction trail with
  | mint =>
    rintro e member
    exact .inl (List.mem_singleton.mp member)
  | @step p bytes flag k body ref q earlier flag' source L valid _ _ _ member _ validEarlier hash
      carrying _ ih =>
    rintro e inTrail
    rcases List.mem_cons.mp inTrail with rfl | inTail
    · exact .inl rfl
    · right
      rcases ih e inTail with rfl | ⟨u, inU, spends⟩
      · obtain ⟨output, found, carries⟩ := carrying
        exact ⟨(p, bytes), List.mem_cons_self, flag, body, ref, flag', source, output, valid,
          member, validEarlier, hash, found, carries⟩
      · exact ⟨u, List.mem_cons_of_mem _ inU, spends⟩

-- A trail ends at a valid honest transaction that mints the token.
theorem trail_mints {scheme honest served p bytes flag k L}
    (trail : Trail scheme honest served p bytes flag k L) :
    ∃ m, L.getLast? = some m ∧ ∃ body, HonestAt scheme honest m.1 m.2 true body ∧
      body.mintsToken = true := by
  induction trail with
  | mint valid mints _ _ => exact ⟨_, rfl, _, valid, mints⟩
  | step _ _ _ _ _ _ _ _ _ _ ih =>
    obtain ⟨m, last, rest⟩ := ih
    refine ⟨m, ?_, rest⟩
    rw [List.getLast?_cons, last]
    rfl

-- A trail never repeats a transaction id.
theorem trail_nodup {scheme honest served p bytes flag k L}
    (binding : TxHashBinding scheme) (once : SpentOnce scheme honest)
    (trail : Trail scheme honest served p bytes flag k L) :
    (L.map fun e => scheme.txHash e.2).Nodup := by
  induction trail with
  | mint => simp
  | @step p bytes flag k body ref q earlier flag' source L valid _ servedFlag _ member less
      validEarlier hash _ trail ih =>
    rw [List.map_cons, List.nodup_cons]
    refine ⟨?_, ih⟩
    intro repeated
    obtain ⟨e, inTail, same⟩ := List.mem_map.mp repeated
    have sameBytes : e.2 = bytes := binding same
    obtain ⟨flagE, bodyE, validE, servedE, _⟩ := trail_relevant trail e inTail
    have sameFlag : flagE = flag := by
      rw [sameBytes] at servedE
      exact Option.some.inj (servedE.symm.trans servedFlag)
    have sameBody : bodyE = body := by
      have decodes := validE.2
      rw [sameBytes, valid.2] at decodes
      exact (Option.some.inj decodes).symm
    have positions := trail_positions trail e inTail
    have validE' : HonestAt scheme honest e.1 bytes flag body := by
      rw [← sameBody, ← sameBytes, ← sameFlag]; exact validE
    have equal := once p bytes flag body e.1 bytes flag body ref valid validE' member member
    omega

-- The first transaction of a trail is a honest one whose followed output carries the token.
theorem trail_head {scheme honest served p bytes flag k L}
    (trail : Trail scheme honest served p bytes flag k L) :
    ∃ body, HonestAt scheme honest p bytes flag body ∧
      ∃ output, body.effectiveOutput flag k = some output ∧ scheme.carries output = true := by
  cases trail with
  | mint valid _ _ carrying => exact ⟨_, valid, carrying⟩
  | step valid _ _ carrying => exact ⟨_, valid, carrying⟩

-- Under the ledger-rule premises every honest transaction whose effective outputs carry the token
-- is on the trail of a walk from a live output: the token's transactions form one chain, spent once.
theorem trail_covers {scheme honest served s sbytes sflag L} {start : OutRef}
    (binding : TxHashBinding scheme) (earlier : InputsEarlier scheme honest)
    (once : SpentOnce scheme honest) (carrier : OneCarrier scheme honest)
    (minted : MintedOnce scheme honest)
    (trail : Trail scheme honest served s sbytes sflag start.index L)
    (hash : scheme.txHash sbytes = start.txId)
    (unspent : ∀ j other flag' source, HonestAt scheme honest j other flag' source →
      start ∉ source.effectiveInputs flag') :
    ∀ t bytes flag body, HonestAt scheme honest t bytes flag body →
      (∃ k : Nat, ∃ output, body.effectiveOutput flag k = some output ∧
        scheme.carries output = true) → (t, bytes) ∈ L := by
  intro t
  induction t using Nat.strongRecOn with
  | _ t ih =>
  intro bytes flag body valid carrying
  rcases carrier.2 t bytes flag body valid carrying with
    ⟨⟨isTrue, mints⟩, _⟩ | ⟨_, ref, inputs, ⟨j', bytes', flag'', body', output', valid', hash',
      found', carries'⟩, _⟩
  · -- The token's one mint ends the trail.
    subst isTrue
    obtain ⟨m, last, mbody, validM, mmints⟩ := trail_mints trail
    have sameAt := minted.2 t m.1 ⟨bytes, body, valid, mints⟩ ⟨m.2, mbody, validM, mmints⟩
    subst sameAt
    have sameBytes : bytes = m.2 := by
      have := valid.1.symm.trans validM.1
      exact (Prod.mk.inj (Option.some.inj this)).1
    subst sameBytes
    exact List.mem_of_getLast? last
  · obtain ⟨j, source_bytes, flagJ, source, less, validJ, hashJ, isSome⟩ :=
      earlier t bytes flag body valid ref inputs
    have sameBytes : bytes' = source_bytes := binding (hash'.trans hashJ.symm)
    subst sameBytes
    have sameBody : body' = source := by
      have := valid'.2.symm.trans validJ.2
      exact Option.some.inj this
    subst sameBody
    -- The two flags are the one the index selects.
    have sameFlag : flag'' = flagJ := by
      obtain ⟨output'', found''⟩ := Option.isSome_iff_exists.mp isSome
      rw [effective_output_branch found', effective_output_branch found'']
    subst sameFlag
    have inTrail := ih j less bytes' flag'' body' validJ ⟨ref.index, output', found', carries'⟩
    rcases trail_spends trail (j, bytes') inTrail with same |
      ⟨u, inU, flagU, bodyU, refU, flagE, sourceU, outputU, validU, memU, validJ', hashU, foundU,
        carriesU⟩
    · -- The first transaction of the trail is the live one: nothing spends its output.
      obtain ⟨hj, hbytes⟩ := Prod.mk.inj same
      subst hj hbytes
      obtain ⟨headBody, validHead, outputHead, foundHead, carriesHead⟩ := trail_head trail
      have sameHeadFlag : sflag = flag'' := by
        have := validHead.1.symm.trans validJ.1
        exact (Prod.mk.inj (Option.some.inj this)).2
      subst sameHeadFlag
      have sameHead : headBody = body' := by
        have := validHead.2.symm.trans validJ.2
        exact Option.some.inj this
      subst sameHead
      have sameIndex := carrier.1 j bytes' sflag headBody validHead ref.index start.index output'
        outputHead found' foundHead carries' carriesHead
      have sameRef : ref = start := by
        cases ref; cases start
        simp only [OutRef.mk.injEq] at *
        exact ⟨hashJ.symm.trans hash, sameIndex⟩
      exact absurd (sameRef ▸ inputs) (unspent t bytes flag body valid)
    · -- Another transaction of the trail spends the same carrying output: it is the same one.
      have sameFlagE : flagE = flag'' := by
        have := validJ'.1.symm.trans validJ.1
        exact (Prod.mk.inj (Option.some.inj this)).2
      subst sameFlagE
      have sameBody : sourceU = body' := by
        have := validJ'.2.symm.trans validJ.2
        exact Option.some.inj this
      subst sameBody
      have sameIndex := carrier.1 j bytes' flagE sourceU validJ' refU.index ref.index outputU
        output' foundU found' carriesU carries'
      have sameRef : refU = ref := by
        cases refU; cases ref
        simp only [OutRef.mk.injEq] at *
        exact ⟨hashU.symm.trans hashJ, sameIndex⟩
      subst sameRef
      have samePosition := once t bytes flag body u.1 u.2 flagU bodyU refU valid validU inputs memU
      subst samePosition
      have : bytes = u.2 := by
        have := valid.1.symm.trans validU.1
        exact (Prod.mk.inj (Option.some.inj this)).1
      subst this
      exact inU

-- An accepted walk from a live output ends at the mint and returns exactly the ids of the
-- transactions whose effective outputs carry the token, each once. The link reasoning is inside
-- the proof so that a mutated link check fails here.
theorem walk_lineage_complete : LineageCompleteness walkLineage := by
  intro scheme archive fuel selectedPoint start honest ids binding decodes earlier once carrier
    minted live accepted
  -- What a checked link tells: the served body is the one the id names, it decodes, and the
  -- result carries the served flag.
  have checked : ∀ id flag body, checkedBody scheme archive id = some (flag, body) →
      ∃ served : ServedTx, archive id = some served ∧ scheme.txHash served.body = id ∧
        scheme.decodeBody served.body = some body ∧ served.valid = flag := by
    intro id flag body followed
    unfold checkedBody at followed
    cases servedAt : archive id with
    | none => simp [servedAt] at followed
    | some servedTx =>
      have hashed : scheme.txHash servedTx.body = id :=
        Classical.byContradiction fun differs => by simp [servedAt, differs] at followed
      cases decoded : scheme.decodeBody servedTx.body with
      | none => simp [servedAt, hashed, decoded] at followed
      | some decodedBody =>
        simp [servedAt, hashed, decoded] at followed
        obtain ⟨sameFlag, sameBody⟩ := followed
        exact ⟨servedTx, rfl, hashed, by rw [sameBody] at decoded; exact decoded, sameFlag⟩
  -- What a followed reference tells: its link is checked, the served flag is the branch its index
  -- selects, and the output there carries the token.
  have link : ∀ ref branch body, carryingBody scheme archive ref = some (branch, body) →
      ∃ served : ServedTx, archive ref.txId = some served ∧
        scheme.txHash served.body = ref.txId ∧ scheme.decodeBody served.body = some body ∧
        served.valid = branch ∧ branch = decide (ref.index < body.outputs.length) ∧
        ∃ output, body.effectiveOutput branch ref.index = some output ∧
          scheme.carries output = true := by
    intro ref branch body followed
    unfold carryingBody at followed
    cases linkChecked : checkedBody scheme archive ref.txId with
    | none => simp [linkChecked] at followed
    | some checkedPair =>
      obtain ⟨flag, checkedValue⟩ := checkedPair
      obtain ⟨served, servedAt, hashed, decoded, servedFlag⟩ := checked _ _ _ linkChecked
      by_cases agrees : flag = decide (ref.index < checkedValue.outputs.length)
      · simp only [linkChecked, agrees, if_true] at followed
        cases named : checkedValue.effectiveOutput (decide (ref.index < checkedValue.outputs.length))
            ref.index with
        | none => simp [named] at followed
        | some output =>
          simp only [named] at followed
          by_cases carries : scheme.carries output = true
          · simp [carries] at followed
            obtain ⟨sameFlag, sameBody⟩ := followed
            subst sameBody
            subst sameFlag
            exact ⟨served, servedAt, hashed, decoded, servedFlag.trans agrees, rfl, output, named,
              carries⟩
          · simp [carries] at followed
      · simp [linkChecked, agrees] at followed
  -- Every accepted walk from a reference made by a honest transaction is a trail.
  have walkIsTrail : ∀ fuel start ids p bytes flag body, HonestAt scheme honest p bytes flag body →
      scheme.txHash bytes = start.txId →
      (body.effectiveOutput flag start.index).isSome = true →
      walkLineage scheme archive fuel selectedPoint start = .ok ids →
      ∃ L, Trail scheme honest (fun id => (archive id).map ServedTx.valid) p bytes flag
          start.index L ∧ ids = L.map fun e => scheme.txHash e.2 := by
    intro fuel
    induction fuel with
    | zero =>
      intro start ids p bytes flag body valid hashed present walked
      simp [walkLineage] at walked
    | succ fuel ih =>
      intro start ids p bytes flag body valid hashed present walked
      simp only [walkLineage] at walked
      cases followed : carryingBody scheme archive start with
      | none => simp [followed] at walked
      | some startPair =>
        obtain ⟨branch, startBody⟩ := startPair
        obtain ⟨served, servedAt, servedHash, servedDecodes, servedFlag, indexBranch, output,
          named, carries⟩ := link start branch startBody followed
        have servedBytes : served.body = bytes := binding (servedHash.trans hashed.symm)
        have sameBody : startBody = body := by
          rw [servedBytes] at servedDecodes
          exact Option.some.inj (servedDecodes.symm.trans valid.2)
        subst sameBody
        -- The honest flag is the branch the index selects, the one the provider served.
        have sameFlag : flag = branch := by
          obtain ⟨output', found'⟩ := Option.isSome_iff_exists.mp present
          rw [effective_output_branch found', indexBranch]
        subst sameFlag
        have servedAs : (fun id => (archive id).map ServedTx.valid) (scheme.txHash bytes) =
            some flag := by
          simp only [hashed, servedAt, Option.map_some, servedFlag]
        simp only [followed] at walked
        by_cases mints : flag = true ∧ startBody.mintsToken = true
        · simp [mints] at walked
          subst walked
          obtain ⟨rfl, mintsToken⟩ := mints
          exact ⟨[(p, bytes)], .mint valid mintsToken servedAs ⟨output, named, carries⟩,
            by simp [hashed]⟩
        · simp [mints] at walked
          -- Following one carrying input: it is an effective input of a honest transaction, so
          -- an earlier honest transaction made it.
          have follow : ∀ input ∈ (startBody.effectiveInputs flag).filter
              (fun input => (carryingBody scheme archive input).isSome),
              ∀ rest, walkLineage scheme archive fuel selectedPoint input = .ok rest →
              start.txId :: rest = ids →
              ∃ L, Trail scheme honest (fun id => (archive id).map ServedTx.valid) p bytes flag
                  start.index L ∧ ids = L.map fun e => scheme.txHash e.2 := by
            intro input member rest walkedRest same
            obtain ⟨inInputs, isCarrying⟩ := List.mem_filter.mp member
            obtain ⟨⟨inputBranch, inputBody⟩, inputFollowed⟩ :=
              Option.isSome_iff_exists.mp isCarrying
            obtain ⟨inputServed, _, inputHash, inputDecodes, _, inputIndexBranch, inputOutput,
              inputNamed, inputCarries⟩ := link input inputBranch inputBody inputFollowed
            obtain ⟨q, earlierBytes, flag', source, less, validEarlier, earlierHash, inputPresent⟩ :=
              earlier p bytes flag startBody valid input inInputs
            have inputBytes : inputServed.body = earlierBytes :=
              binding (inputHash.trans earlierHash.symm)
            have inputSource : inputBody = source := by
              rw [inputBytes] at inputDecodes
              exact Option.some.inj (inputDecodes.symm.trans validEarlier.2)
            subst inputSource
            have inputFlag : flag' = inputBranch := by
              obtain ⟨output', found'⟩ := Option.isSome_iff_exists.mp inputPresent
              rw [effective_output_branch found', inputIndexBranch]
            subst inputFlag
            obtain ⟨L, trail, restIds⟩ := ih input rest q earlierBytes flag' inputBody
              validEarlier earlierHash inputPresent walkedRest
            refine ⟨(p, bytes) :: L, .step valid (by simpa using mints) servedAs
              ⟨output, named, carries⟩ inInputs less validEarlier earlierHash
              ⟨inputOutput, inputNamed, inputCarries⟩ trail, ?_⟩
            rw [← same, restIds, List.map_cons, hashed]
          cases candidates : (startBody.effectiveInputs flag).filter
              (fun input => (carryingBody scheme archive input).isSome) with
          | nil => simp [candidates] at walked
          | cons input others =>
            have member : input ∈ (startBody.effectiveInputs flag).filter
                (fun input => (carryingBody scheme archive input).isSome) := by
              rw [candidates]; simp
            cases others with
            | nil =>
              cases walkedRest : walkLineage scheme archive fuel selectedPoint input with
              | error refusal => simp [candidates, walkedRest] at walked
              | ok rest =>
                exact follow input member rest walkedRest
                  (by simpa [candidates, walkedRest] using walked)
            | cons other more =>
              first
                | (simp [candidates] at walked; done)
                | (cases walkedRest : walkLineage scheme archive fuel selectedPoint input with
                    | error refusal => simp [candidates, walkedRest] at walked
                    | ok rest =>
                      exact follow input member rest walkedRest
                        (by simpa [candidates, walkedRest] using walked))
  obtain ⟨i, bytes, flag, body, output, valid, hashed, named, carries, unspent⟩ := live
  obtain ⟨L, trail, rfl⟩ := walkIsTrail fuel start ids i bytes flag body valid hashed
    (by simp [named]) accepted
  have covers := trail_covers binding earlier once carrier minted trail hashed unspent
  refine ⟨fun id => ⟨?_, ?_⟩, ?_, trail_nodup binding once trail⟩
  · intro member
    obtain ⟨e, inTrail, rfl⟩ := List.mem_map.mp member
    obtain ⟨flagE, bodyE, validE, _, kE, outputE, foundE, carriesE⟩ :=
      trail_relevant trail e inTrail
    exact ⟨(e.2, flagE), List.mem_of_getElem? validE.1, rfl, bodyE, validE.2, kE, outputE, foundE,
      carriesE⟩
  · rintro ⟨entry, inHonest, rfl, bodyE, decoded, kE, outputE, foundE, carriesE⟩
    obtain ⟨t, placed⟩ := List.mem_iff_getElem?.mp inHonest
    obtain ⟨bytesE, flagE⟩ := entry
    exact List.mem_map.mpr ⟨(t, bytesE), covers t bytesE flagE bodyE ⟨placed, decoded⟩
      ⟨kE, outputE, foundE, carriesE⟩, rfl⟩
  · obtain ⟨m, last, bodyM, validM, mints⟩ := trail_mints trail
    refine ⟨(m.2, true), List.mem_of_getElem? validM.1, ?_, rfl, bodyM, validM.2, mints⟩
    rw [List.getLast?_map, last]
    rfl

end Lockness
