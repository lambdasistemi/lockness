import Lockness.Frontier

namespace Lockness

-- What an accepted reference is, read back from the check.
theorem checkRef_carrying {scheme : LineageScheme} {archive : Archive} {ref : OutRef}
    {branch : Bool} {body : TxBody}
    (found : checkRef scheme archive ref = .carrying branch body) :
    ∃ flag, checkedBody scheme archive ref.txId = some (flag, body) ∧
      branch = decide (ref.index < body.outputs.length) ∧ flag = branch ∧
      ∃ output, body.effectiveOutput branch ref.index = some output ∧
        scheme.carries output = true := by
  unfold checkRef at found
  split at found
  · cases found
  · rename_i flag body' hbody
    simp only at found
    split at found
    · rename_i hflag
      split at found
      · cases found
      · rename_i output hout
        split at found
        · rename_i hcarries
          cases found
          exact ⟨flag, hbody, rfl, hflag, output, hout, hcarries⟩
        · cases found
    · cases found

theorem checkRef_plain {scheme : LineageScheme} {archive : Archive} {ref : OutRef}
    (found : checkRef scheme archive ref = .plain) :
    ∃ flag body output, checkedBody scheme archive ref.txId = some (flag, body) ∧
      body.effectiveOutput (decide (ref.index < body.outputs.length)) ref.index = some output ∧
      scheme.carries output = false := by
  unfold checkRef at found
  split at found
  · cases found
  · rename_i flag body hbody
    simp only at found
    split at found
    · split at found
      · cases found
      · rename_i output hout
        split at found
        · cases found
        · rename_i hcarries
          exact ⟨flag, body, output, hbody, hout, by simpa using hcarries⟩
    · cases found

-- Content addressing: every archive that accepts an id serves the same body for it.
def BodiesAgree (scheme : LineageScheme) : Prop :=
  ∀ (first second : Archive) (id : Bytes) (flag flag' : Bool) (body body' : TxBody),
    checkedBody scheme first id = some (flag, body) →
    checkedBody scheme second id = some (flag', body') → body = body'

-- Two archives that both accept a reference agree on what it is.
theorem checkRef_agree {scheme : LineageScheme} (agree : BodiesAgree scheme)
    {first second : Archive} {ref : OutRef} {branch : Bool} {body : TxBody}
    (one : checkRef scheme first ref = .carrying branch body)
    (two : checkRef scheme second ref ≠ .failed) :
    checkRef scheme second ref = .carrying branch body := by
  obtain ⟨flag, hbody, hbranch, -, output, hout, hcarries⟩ := checkRef_carrying one
  cases hsecond : checkRef scheme second ref with
  | failed => exact absurd hsecond two
  | plain =>
    obtain ⟨flag', body', output', hbody', hout', hcarries'⟩ := checkRef_plain hsecond
    have same := agree _ _ _ _ _ _ _ hbody hbody'
    subst same
    rw [← hbranch, hout] at hout'
    cases hout'
    rw [hcarries] at hcarries'
    cases hcarries'
  | carrying branch' body' =>
    obtain ⟨flag', hbody', hbranch', -⟩ := checkRef_carrying hsecond
    have same := agree _ _ _ _ _ _ _ hbody hbody'
    subst same
    rw [hbranch, ← hbranch']

-- The body a carrying reference is verified against depends on its id alone.
theorem checkRef_carrying_body {scheme : LineageScheme} (agree : BodiesAgree scheme)
    {first second : Archive} {one two : OutRef} {branch branch' : Bool} {body body' : TxBody}
    (same : one.txId = two.txId)
    (checkedOne : checkRef scheme first one = .carrying branch body)
    (checkedTwo : checkRef scheme second two = .carrying branch' body') : body = body' := by
  obtain ⟨flag, hbody, -⟩ := checkRef_carrying checkedOne
  obtain ⟨flag', hbody', -⟩ := checkRef_carrying checkedTwo
  rw [same] at hbody
  exact agree _ _ _ _ _ _ _ hbody hbody'

-- The references a walk meets: the starts, and every effective input of a carrying reference the
-- walk neither stops at nor ends at a mint.
inductive Met (scheme : LineageScheme) (archive : Archive) (stop : Bytes → Bool → Bool)
    (starts : List OutRef) : OutRef → Prop
  | start {r : OutRef} : r ∈ starts → Met scheme archive stop starts r
  | follow {r input : OutRef} {branch : Bool} {body : TxBody} :
      Met scheme archive stop starts r → checkRef scheme archive r = .carrying branch body →
      stop r.txId branch = false → ¬ (branch = true ∧ body.mintsToken = true) →
      input ∈ body.effectiveInputs branch → Met scheme archive stop starts input

section met
variable {scheme : LineageScheme} {archive : Archive} {stop : Bytes → Bool → Bool}

theorem Met.mono {starts starts' : List OutRef} (covered : ∀ s ∈ starts, Met scheme archive stop starts' s)
    {r : OutRef} (met : Met scheme archive stop starts r) : Met scheme archive stop starts' r := by
  induction met with
  | start member => exact covered _ member
  | follow _ checked stopped notMint member ih => exact .follow ih checked stopped notMint member

theorem Met.of_tail {starts : List OutRef} {x r : OutRef} (met : Met scheme archive stop starts r) :
    Met scheme archive stop (x :: starts) r :=
  met.mono fun _ member => .start (List.mem_cons_of_mem _ member)

theorem Met.nil {r : OutRef} (met : Met scheme archive stop [] r) : False := by
  induction met with
  | start member => simp at member
  | follow _ _ _ _ _ ih => exact ih

-- A reference that is not followed adds nothing to the references met after it.
theorem Met.cons_stopped {starts : List OutRef} {x r : OutRef}
    (stopped : ∀ branch body, checkRef scheme archive x = .carrying branch body →
      stop x.txId branch = false → ¬ (branch = true ∧ body.mintsToken = true) → False)
    (met : Met scheme archive stop (x :: starts) r) :
    r = x ∨ Met scheme archive stop starts r := by
  induction met with
  | start member =>
    rcases List.mem_cons.mp member with rfl | member
    · exact .inl rfl
    · exact .inr (.start member)
  | follow _ checked stopCheck notMint member ih =>
    rcases ih with rfl | ih
    · exact absurd (stopped _ _ checked stopCheck notMint) id
    · exact .inr (.follow ih checked stopCheck notMint member)

-- A followed reference is replaced by its effective inputs.
theorem Met.cons_followed {starts : List OutRef} {x r : OutRef} {branch : Bool} {body : TxBody}
    (checked : checkRef scheme archive x = .carrying branch body)
    (met : Met scheme archive stop (x :: starts) r) :
    r = x ∨ Met scheme archive stop (body.effectiveInputs branch ++ starts) r := by
  induction met with
  | start member =>
    rcases List.mem_cons.mp member with rfl | member
    · exact .inl rfl
    · exact .inr (.start (List.mem_append_right _ member))
  | @follow r' input branch' body' _ checked' stopCheck' notMint' member' ih =>
    rcases ih with rfl | ih
    · rw [checked] at checked'
      cases checked'
      exact .inr (.start (List.mem_append_left _ member'))
    · exact .inr (.follow ih checked' stopCheck' notMint' member')

theorem Met.of_followed {starts : List OutRef} {x r : OutRef} {branch : Bool} {body : TxBody}
    (checked : checkRef scheme archive x = .carrying branch body)
    (stopCheck : stop x.txId branch = false) (notMint : ¬ (branch = true ∧ body.mintsToken = true))
    (met : Met scheme archive stop (body.effectiveInputs branch ++ starts) r) :
    Met scheme archive stop (x :: starts) r :=
  met.mono fun s member => by
    rcases List.mem_append.mp member with member | member
    · exact .follow (.start (List.mem_cons_self ..)) checked stopCheck notMint member
    · exact .start (List.mem_cons_of_mem _ member)

end met


section steps
variable {scheme : LineageScheme} {archive : Archive} {point : Chainpoint}
  {stop : Bytes → Bool → Bool}

-- What an accepted walk over a work list holds: it extends the walk so far; every must-carry entry
-- carries; every reference met has an accepted link and, when it carries, is entered or reached
-- according to the stop; and everything entered or reached was met.
theorem walkSteps_ok :
    ∀ (fuel : Nat) (todo : List (OutRef × Bool)) (acc w : GraphWalk),
      walkSteps scheme archive point stop fuel todo acc = .ok w →
      (∃ more, w.visited = acc.visited ++ more) ∧ (∃ more, w.reached = acc.reached ++ more) ∧
      (∀ e ∈ todo, e.2 = true → checkRef scheme archive e.1 ≠ .plain) ∧
      (∀ r, Met scheme archive stop (todo.map Prod.fst) r →
        checkRef scheme archive r ≠ .failed ∧
        ∀ branch body, checkRef scheme archive r = .carrying branch body →
          (stop r.txId branch = true → (r.txId, branch) ∈ w.reached) ∧
          (stop r.txId branch = false → r.txId ∈ w.visited)) ∧
      (∀ id ∈ w.visited, id ∈ acc.visited ∨ ∃ r branch body,
        Met scheme archive stop (todo.map Prod.fst) r ∧
        checkRef scheme archive r = .carrying branch body ∧ stop r.txId branch = false ∧
        r.txId = id) ∧
      (∀ item ∈ w.reached, item ∈ acc.reached ∨ ∃ r body,
        Met scheme archive stop (todo.map Prod.fst) r ∧
        checkRef scheme archive r = .carrying item.2 body ∧ stop r.txId item.2 = true ∧
        r.txId = item.1) := by
  intro fuel
  induction fuel with
  | zero =>
    intro todo acc w h
    cases todo with
    | nil =>
      simp only [walkSteps, Except.ok.injEq] at h
      subst h
      refine ⟨⟨[], by simp⟩, ⟨[], by simp⟩, by simp, ?_, ?_, ?_⟩
      · intro r met; exact met.nil.elim
      · intro id member; exact .inl member
      · intro item member; exact .inl member
    | cons e rest => simp [walkSteps] at h
  | succ n ih =>
    intro todo acc w h
    cases todo with
    | nil =>
      simp only [walkSteps, Except.ok.injEq] at h
      subst h
      refine ⟨⟨[], by simp⟩, ⟨[], by simp⟩, by simp, ?_, ?_, ?_⟩
      · intro r met; exact met.nil.elim
      · intro id member; exact .inl member
      · intro item member; exact .inl member
    | cons e rest =>
      obtain ⟨ref, must⟩ := e
      cases hc : checkRef scheme archive ref with
      | failed => simp [walkSteps, hc] at h
      | plain =>
        cases must with
        | true => simp [walkSteps, hc] at h
        | false =>
          simp only [walkSteps, hc, Bool.false_eq_true, ↓reduceIte] at h
          obtain ⟨visitedMore, reachedMore, musts, met, listed, reachedListed⟩ := ih rest acc w h
          have noExpand : ∀ branch body, checkRef scheme archive ref = .carrying branch body →
              stop ref.txId branch = false → ¬ (branch = true ∧ body.mintsToken = true) → False := by
            intro branch body carrying
            rw [hc] at carrying
            cases carrying
          refine ⟨visitedMore, reachedMore, ?_, ?_, ?_, ?_⟩
          · intro e member isTrue
            rcases List.mem_cons.mp member with rfl | member
            · simp at isTrue
            · exact musts e member isTrue
          · intro r metHere
            rcases Met.cons_stopped noExpand (by simpa using metHere) with rfl | metHere
            · refine ⟨by rw [hc]; simp, ?_⟩
              intro branch body carrying
              rw [hc] at carrying
              cases carrying
            · exact met r (by simpa using metHere)
          · intro id member
            rcases listed id member with member | ⟨r, branch, body, metR, checked, stopped, same⟩
            · exact .inl member
            · exact .inr ⟨r, branch, body, by simpa using metR.of_tail, checked, stopped, same⟩
          · intro item member
            rcases reachedListed item member with member | ⟨r, body, metR, checked, stopped, same⟩
            · exact .inl member
            · exact .inr ⟨r, body, by simpa using metR.of_tail, checked, stopped, same⟩
      | carrying branch body =>
        by_cases hs : stop ref.txId branch = true
        · simp only [walkSteps, hc, hs, ↓reduceIte] at h
          obtain ⟨vm, ⟨rm, rmEq⟩, musts, met, listed, reachedListed⟩ := ih rest _ w h
          have noExpand : ∀ branch' body', checkRef scheme archive ref = .carrying branch' body' →
              stop ref.txId branch' = false → ¬ (branch' = true ∧ body'.mintsToken = true) →
              False := by
            intro branch' body' carrying stopped
            rw [hc] at carrying
            cases carrying
            rw [hs] at stopped
            cases stopped
          have inReached : (ref.txId, branch) ∈ w.reached := by
            rw [rmEq]; simp
          refine ⟨vm, ⟨(ref.txId, branch) :: rm, by rw [rmEq]; simp⟩, ?_, ?_, ?_, ?_⟩
          · intro e member isTrue
            rcases List.mem_cons.mp member with rfl | member
            · rw [hc]; simp
            · exact musts e member isTrue
          · intro r metHere
            rcases Met.cons_stopped noExpand (by simpa using metHere) with rfl | metHere
            · refine ⟨by rw [hc]; simp, ?_⟩
              intro branch' body' carrying
              rw [hc] at carrying
              cases carrying
              refine ⟨fun _ => inReached, fun stopped => ?_⟩
              rw [hs] at stopped
              cases stopped
            · exact met r (by simpa using metHere)
          · intro id member
            rcases listed id member with member | ⟨r, branch', body', metR, checked, stopped, same⟩
            · exact .inl member
            · exact .inr ⟨r, branch', body', by simpa using metR.of_tail, checked, stopped, same⟩
          · intro item member
            rcases reachedListed item member with member | ⟨r, body', metR, checked, stopped, same⟩
            · rcases List.mem_append.mp member with member | member
              · exact .inl member
              · simp only [List.mem_singleton] at member
                subst member
                exact .inr ⟨ref, body, .start (by simp), hc, hs, rfl⟩
            · exact .inr ⟨r, body', by simpa using metR.of_tail, checked, stopped, same⟩
        · have hs' : stop ref.txId branch = false := by simpa using hs
          by_cases hm : branch = true ∧ body.mintsToken = true
          · simp only [walkSteps, hc, hs] at h
            rw [if_pos hm] at h
            obtain ⟨⟨vm, vmEq⟩, rm, musts, met, listed, reachedListed⟩ := ih rest _ w h
            have noExpand : ∀ branch' body', checkRef scheme archive ref = .carrying branch' body' →
                stop ref.txId branch' = false → ¬ (branch' = true ∧ body'.mintsToken = true) →
                False := by
              intro branch' body' carrying _ notMint
              rw [hc] at carrying
              cases carrying
              exact notMint hm
            have inVisited : ref.txId ∈ w.visited := by
              rw [vmEq]; simp
            refine ⟨⟨ref.txId :: vm, by rw [vmEq]; simp⟩, rm, ?_, ?_, ?_, ?_⟩
            · intro e member isTrue
              rcases List.mem_cons.mp member with rfl | member
              · rw [hc]; simp
              · exact musts e member isTrue
            · intro r metHere
              rcases Met.cons_stopped noExpand (by simpa using metHere) with rfl | metHere
              · refine ⟨by rw [hc]; simp, ?_⟩
                intro branch' body' carrying
                rw [hc] at carrying
                cases carrying
                exact ⟨fun stopped => (by rw [hs'] at stopped; cases stopped), fun _ => inVisited⟩
              · exact met r (by simpa using metHere)
            · intro id member
              rcases listed id member with member | ⟨r, branch', body', metR, checked, stopped, same⟩
              · rcases List.mem_append.mp member with member | member
                · exact .inl member
                · simp only [List.mem_singleton] at member
                  subst member
                  exact .inr ⟨ref, branch, body, .start (by simp), hc, hs', rfl⟩
              · exact .inr ⟨r, branch', body', by simpa using metR.of_tail, checked, stopped, same⟩
            · intro item member
              rcases reachedListed item member with member | ⟨r, body', metR, checked, stopped, same⟩
              · exact .inl member
              · exact .inr ⟨r, body', by simpa using metR.of_tail, checked, stopped, same⟩
          · simp only [walkSteps, hc, hs] at h
            rw [if_neg hm] at h
            obtain ⟨⟨vm, vmEq⟩, rm, musts, met, listed, reachedListed⟩ := ih _ _ w h
            have inVisited : ref.txId ∈ w.visited := by
              rw [vmEq]; simp
            have expand : ∀ r, Met scheme archive stop
                (body.effectiveInputs branch ++ rest.map Prod.fst) r →
                Met scheme archive stop (((ref, false) :: rest).map Prod.fst) r := by
              intro r metR
              simpa using Met.of_followed hc hs' hm metR
            have contract : ∀ r, Met scheme archive stop (((ref, false) :: rest).map Prod.fst) r →
                r = ref ∨ Met scheme archive stop
                  (((body.effectiveInputs branch).map (fun input => (input, false)) ++ rest).map
                    Prod.fst) r := by
              intro r metR
              rcases Met.cons_followed hc (by simpa using metR) with rfl | metR
              · exact .inl rfl
              · exact .inr (by simpa [List.map_append, List.map_map, Function.comp_def] using metR)
            refine ⟨⟨ref.txId :: vm, by rw [vmEq]; simp⟩, rm, ?_, ?_, ?_, ?_⟩
            · intro e member isTrue
              rcases List.mem_cons.mp member with rfl | member
              · rw [hc]; simp
              · exact musts e (List.mem_append_right _ member) isTrue
            · intro r metHere
              rcases contract r metHere with rfl | metHere
              · refine ⟨by rw [hc]; simp, ?_⟩
                intro branch' body' carrying
                rw [hc] at carrying
                cases carrying
                exact ⟨fun stopped => (by rw [hs'] at stopped; cases stopped), fun _ => inVisited⟩
              · exact met r metHere
            · intro id member
              rcases listed id member with member | ⟨r, branch', body', metR, checked, stopped, same⟩
              · rcases List.mem_append.mp member with member | member
                · exact .inl member
                · simp only [List.mem_singleton] at member
                  subst member
                  exact .inr ⟨ref, branch, body, .start (by simp), hc, hs', rfl⟩
              · refine .inr ⟨r, branch', body', ?_, checked, stopped, same⟩
                apply expand
                simpa [List.map_append, List.map_map, Function.comp_def] using metR
            · intro item member
              rcases reachedListed item member with member | ⟨r, body', metR, checked, stopped, same⟩
              · exact .inl member
              · refine .inr ⟨r, body', ?_, checked, stopped, same⟩
                apply expand
                simpa [List.map_append, List.map_map, Function.comp_def] using metR

end steps

-- The walk from the starts: the same facts about the starts themselves.
theorem walkGraph_ok {scheme : LineageScheme} {archive : Archive} {point : Chainpoint}
    {stop : Bytes → Bool → Bool} {fuel : Nat} {starts : List OutRef} {w : GraphWalk}
    (h : walkGraph scheme archive fuel point stop starts = .ok w) :
    (∀ s ∈ starts, checkRef scheme archive s ≠ .plain) ∧
    (∀ r, Met scheme archive stop starts r →
      checkRef scheme archive r ≠ .failed ∧
      ∀ branch body, checkRef scheme archive r = .carrying branch body →
        (stop r.txId branch = true → (r.txId, branch) ∈ w.reached) ∧
        (stop r.txId branch = false → r.txId ∈ w.visited)) ∧
    (∀ id ∈ w.visited, ∃ r branch body, Met scheme archive stop starts r ∧
      checkRef scheme archive r = .carrying branch body ∧ stop r.txId branch = false ∧
      r.txId = id) ∧
    (∀ item ∈ w.reached, ∃ r body, Met scheme archive stop starts r ∧
      checkRef scheme archive r = .carrying item.2 body ∧ stop r.txId item.2 = true ∧
      r.txId = item.1) := by
  obtain ⟨-, -, musts, met, listed, reachedListed⟩ := walkSteps_ok _ _ _ _ h
  simp only [List.map_map, Function.comp_def, List.map_id'] at met listed reachedListed
  refine ⟨fun s member => musts (s, true) (by simpa using member) rfl, met, ?_, ?_⟩
  · intro id member
    rcases listed id member with member | found
    · simp at member
    · exact found
  · intro item member
    rcases reachedListed item member with member | found
    · simp at member
    · exact found

-- Stopping only removes references from the walk: whatever a walk meets, the walk that stops
-- nowhere meets.
theorem Met.relax {scheme : LineageScheme} {archive : Archive} {stop : Bytes → Bool → Bool}
    {starts : List OutRef} {r : OutRef} (met : Met scheme archive stop starts r) :
    Met scheme archive (fun _ _ => false) starts r := by
  induction met with
  | start member => exact .start member
  | follow _ checked _ notMint member ih => exact .follow ih checked rfl notMint member

-- An id is cached behind an item exactly when an entry for the item holds it.
theorem mem_cachedIds {cache : Cache} {item : FrontierItem} {id : Bytes} :
    id ∈ cachedIds cache item ↔ ∃ entry ∈ cache, entry.1 = item ∧ id ∈ entry.2 := by
  unfold cachedIds
  constructor
  · intro found
    obtain ⟨entry, kept, inEntry⟩ := List.mem_flatMap.mp found
    obtain ⟨hentry, key⟩ := List.mem_filter.mp kept
    exact ⟨entry, hentry, of_decide_eq_true key, inEntry⟩
  · rintro ⟨entry, hentry, key, inEntry⟩
    exact List.mem_flatMap.mpr ⟨entry, List.mem_filter.mpr ⟨hentry, decide_eq_true key⟩, inEntry⟩

-- A reference met by the walk that built a cache entry: the references behind an item, in the
-- archive the cache was built in.
def Behind (scheme : LineageScheme) (built : Archive) (cache : Cache) (item : FrontierItem)
    (r : OutRef) : Prop :=
  ∃ entry ∈ cache, entry.1 = item ∧
    ∃ ρ fuel point walk, ρ.txId = item.1 ∧ (∃ body, checkRef scheme built ρ = .carrying item.2 body) ∧
      walkToMints scheme built fuel point [ρ] = .ok walk ∧ walk.visited = entry.2 ∧
      Met scheme built (fun _ _ => false) [ρ] r

-- The item itself is behind the item: the cache entry's walk starts at a reference to it.
theorem Behind.item {scheme : LineageScheme} {built : Archive} {cache : Cache} {part : GraphWalk}
    (built' : ReachedBuilt scheme built cache part) {item : FrontierItem}
    (member : item ∈ cache.map Prod.fst) (reached : item ∈ part.reached) :
    ∃ ρ body, ρ.txId = item.1 ∧ checkRef scheme built ρ = .carrying item.2 body ∧
      Behind scheme built cache item ρ := by
  obtain ⟨entry, hentry, hitem⟩ := List.mem_map.mp member
  obtain ⟨ρ, fuel, point, walk, hid, hbranch, hwalk, hvisited⟩ :=
    built' entry hentry (hitem ▸ reached)
  have carrying : ∃ body, checkRef scheme built ρ = .carrying item.2 body := by
    unfold refBranch at hbranch
    cases hc : checkRef scheme built ρ with
    | failed => rw [hc] at hbranch; cases hbranch
    | plain => rw [hc] at hbranch; cases hbranch
    | carrying branch body =>
      rw [hc] at hbranch
      cases hbranch
      rw [← hitem]
      exact ⟨body, rfl⟩
  obtain ⟨body, hc⟩ := carrying
  refine ⟨ρ, body, by rw [← hitem]; exact hid, hc, entry, hentry, hitem, ρ, fuel, point,
    walk, by rw [← hitem]; exact hid, ⟨body, hc⟩, hwalk, hvisited, .start (by simp)⟩

-- What an item reached by the walk now carries in the cache's archive carries now: the walk
-- that built the cache entry meets only references the walk now meets, on the same branches.
theorem behind_transfer {scheme : LineageScheme} (agree : BodiesAgree scheme)
    {now built : Archive} {starts : List OutRef} {ρ : OutRef}
    (nowOk : ∀ r, Met scheme now (fun _ _ => false) starts r → checkRef scheme now r ≠ .failed)
    (base : ∃ q, Met scheme now (fun _ _ => false) starts q ∧ q.txId = ρ.txId ∧
      ∀ branch body, checkRef scheme built ρ = .carrying branch body →
        checkRef scheme now q = .carrying branch body)
    {r : OutRef} (met : Met scheme built (fun _ _ => false) [ρ] r) :
    ∀ branch body, checkRef scheme built r = .carrying branch body →
      ∃ q, Met scheme now (fun _ _ => false) starts q ∧ q.txId = r.txId ∧
        checkRef scheme now q = .carrying branch body := by
  induction met with
  | @start r₀ member =>
    intro branch body carrying
    obtain rfl : r₀ = ρ := by simpa using member
    obtain ⟨q, metQ, same, found⟩ := base
    exact ⟨q, metQ, same, found branch body carrying⟩
  | @follow r'' input brr bodyr _ checked _ notMint member ih =>
    intro branch body carrying
    obtain ⟨q, metQ, same, found⟩ := ih brr bodyr checked
    have metInput : Met scheme now (fun _ _ => false) starts input :=
      .follow metQ found rfl notMint member
    exact ⟨input, metInput, rfl,
      checkRef_agree agree carrying (nowOk input metInput)⟩


section equivalence
variable {scheme : LineageScheme} {now built : Archive} {fuel fuel' : Nat} {point : Chainpoint}
  {cache : Cache} {starts : List OutRef} {full part : GraphWalk} {stop : Bytes → Bool → Bool}

-- Every id a cache entry holds behind an item the frontier walk reached is one the walk to the
-- mints holds: the walk that built the entry meets only references the walk now meets.
theorem entry_sound (agree : BodiesAgree scheme) (built' : ReachedBuilt scheme built cache part)
    (fullOk : walkGraph scheme now fuel point (fun _ _ => false) starts = .ok full)
    (partOk : walkGraph scheme now fuel' point stop starts = .ok part)
    {entry : FrontierItem × List Bytes} (hentry : entry ∈ cache) (reached : entry.1 ∈ part.reached) :
    ∀ id ∈ entry.2, id ∈ full.visited := by
  obtain ⟨-, fullMet, -, -⟩ := walkGraph_ok fullOk
  obtain ⟨-, -, -, partReached⟩ := walkGraph_ok partOk
  intro id inEntry
  obtain ⟨r, body, metR, carrying, -, same⟩ := partReached _ reached
  have metFull : Met scheme now (fun _ _ => false) starts r := metR.relax
  obtain ⟨ρ, fuel₁, point₁, walk₁, hid, hbranch, hwalk, hvisited⟩ := built' entry hentry reached
  obtain ⟨-, builtMet, builtListed, -⟩ := walkGraph_ok hwalk
  rw [← hvisited] at inEntry
  obtain ⟨r', branch', body', metR', carrying', -, rfl⟩ := builtListed _ inEntry
  have hρ : ∃ bodyρ, checkRef scheme built ρ = .carrying entry.1.2 bodyρ := by
    unfold refBranch at hbranch
    cases hc : checkRef scheme built ρ with
    | failed => rw [hc] at hbranch; cases hbranch
    | plain => rw [hc] at hbranch; cases hbranch
    | carrying branch bodyρ =>
      rw [hc] at hbranch
      cases hbranch
      exact ⟨bodyρ, rfl⟩
  obtain ⟨bodyρ, hρ⟩ := hρ
  have nowOk : ∀ r, Met scheme now (fun _ _ => false) starts r →
      checkRef scheme now r ≠ .failed := fun r met => (fullMet r met).1
  have base : ∃ q, Met scheme now (fun _ _ => false) starts q ∧ q.txId = ρ.txId ∧
      ∀ branch body, checkRef scheme built ρ = .carrying branch body →
        checkRef scheme now q = .carrying branch body := by
    refine ⟨r, metFull, by rw [same, hid], ?_⟩
    intro branch₁ body₁ carrying₁
    rw [hρ] at carrying₁
    cases carrying₁
    have bodyEq : body = bodyρ :=
      checkRef_carrying_body agree (by rw [same, hid]) carrying hρ
    rw [bodyEq] at carrying
    exact carrying
  obtain ⟨q, metQ, sameQ, foundQ⟩ :=
    behind_transfer agree nowOk base metR' branch' body' carrying'
  have inFull := ((fullMet q metQ).2 branch' body' foundQ).2 rfl
  rw [sameQ] at inFull
  exact inFull

-- The ids the walk to the mints holds are those the frontier walk entered or the cache holds
-- behind an item it reached, and conversely, whatever stops the frontier walk, provided every
-- item it stops at is one the cache holds.
theorem equivalence_core (agree : BodiesAgree scheme) (built' : ReachedBuilt scheme built cache part)
    (fullOk : walkGraph scheme now fuel point (fun _ _ => false) starts = .ok full)
    (partOk : walkGraph scheme now fuel' point stop starts = .ok part)
    (stopKeys : ∀ id branch, stop id branch = true → (id, branch) ∈ cache.map Prod.fst) :
    ∀ id, id ∈ full.visited ↔ id ∈ knownIds cache part := by
  obtain ⟨-, fullMet, fullListed, -⟩ := walkGraph_ok fullOk
  obtain ⟨-, partMet, partListed, partReached⟩ := walkGraph_ok partOk
  -- A reference the frontier walk stops at is an item of the cache with a walk behind it, and
  -- the walk now meets the item's references, the cache's and its own, on the same branch.
  have reachedBehind : ∀ r branch body, Met scheme now stop starts r →
      checkRef scheme now r = .carrying branch body → stop r.txId branch = true →
      (r.txId, branch) ∈ part.reached →
      ∃ r', Behind scheme built cache (r.txId, branch) r' ∧ r'.txId = r.txId ∧
        ∃ body', checkRef scheme built r' = .carrying branch body' := by
    intro r branch body metR carrying stopped inReached
    obtain ⟨ρ, bodyρ, hid, hρ, behind⟩ := Behind.item built' (stopKeys _ _ stopped) inReached
    exact ⟨ρ, behind, hid, bodyρ, hρ⟩
  intro id
  constructor
  · -- Every id the walk to the mints holds is entered by the frontier walk or behind a reached item.
    intro member
    obtain ⟨r, branch, body, metR, carrying, -, rfl⟩ := fullListed id member
    have cover : ∀ r, Met scheme now (fun _ _ => false) starts r →
        ∀ branch body, checkRef scheme now r = .carrying branch body →
        (∃ q, Met scheme now stop starts q ∧ q.txId = r.txId ∧
          checkRef scheme now q = .carrying branch body ∧ stop q.txId branch = false) ∨
        (∃ f ∈ part.reached, ∃ r', Behind scheme built cache f r' ∧ r'.txId = r.txId ∧
          ∃ body', checkRef scheme built r' = .carrying branch body') := by
      intro r metR
      induction metR with
      | start startMember =>
        intro branch body carrying
        have metP : Met scheme now stop starts _ := .start startMember
        obtain ⟨-, facts⟩ := partMet _ metP
        obtain ⟨reached, visited⟩ := facts branch body carrying
        cases hs : stop _ branch with
        | false => exact .inl ⟨_, metP, rfl, carrying, hs⟩
        | true =>
          obtain ⟨r', behind, same, body', found⟩ := reachedBehind _ branch body metP carrying hs (reached hs)
          exact .inr ⟨_, reached hs, r', behind, same, body', found⟩
      | @follow r'' input brr bodyr metR'' checked _ notMint member ih =>
        intro branch body carrying
        rcases ih brr bodyr checked with
          ⟨q, metQ, same, foundQ, stopQ⟩ | ⟨f, fReached, r', behind, same, body', foundR'⟩
        · have metInput : Met scheme now stop starts input := .follow metQ foundQ stopQ notMint member
          obtain ⟨-, facts⟩ := partMet _ metInput
          obtain ⟨reached, visited⟩ := facts branch body carrying
          cases hs : stop input.txId branch with
          | false => exact .inl ⟨input, metInput, rfl, carrying, hs⟩
          | true =>
            obtain ⟨r', behind, same, body', found⟩ :=
              reachedBehind _ branch body metInput carrying hs (reached hs)
            exact .inr ⟨_, reached hs, r', behind, same, body', found⟩
        · right
          refine ⟨f, fReached, ?_⟩
          obtain ⟨entry, hentry, hitem, ρ, fuel₁, point₁, walk₁, hid, hρ, hwalk, hvisited, metR'⟩ :=
            behind
          obtain ⟨-, builtMet, -⟩ := walkGraph_ok hwalk
          have bodyEq : body' = bodyr := checkRef_carrying_body agree same foundR' checked
          subst bodyEq
          have notMint' : ¬ (brr = true ∧ body'.mintsToken = true) := notMint
          have metInput : Met scheme built (fun _ _ => false) [ρ] input :=
            .follow metR' foundR' rfl notMint' member
          exact ⟨input, ⟨entry, hentry, hitem, ρ, fuel₁, point₁, walk₁, hid, hρ, hwalk,
            hvisited, metInput⟩, rfl, body,
            checkRef_agree agree carrying (builtMet input metInput).1⟩
    rcases cover r metR branch body carrying with ⟨q, metQ, same, foundQ, stopQ⟩ |
        ⟨f, fReached, r', behind, same, body', foundR'⟩
    · obtain ⟨-, facts⟩ := partMet q metQ
      have inVisited := (facts branch body foundQ).2 stopQ
      unfold knownIds
      exact List.mem_append_left _ (same ▸ inVisited)
    · obtain ⟨entry, hentry, hitem, ρ, fuel₁, point₁, walk₁, hid, hρ, hwalk, hvisited, metR'⟩ :=
        behind
      obtain ⟨-, builtMet, -⟩ := walkGraph_ok hwalk
      have inWalk := ((builtMet r' metR').2 branch body' foundR').2 rfl
      unfold knownIds
      refine List.mem_append_right _ (List.mem_flatMap.mpr ⟨f, fReached, ?_⟩)
      exact mem_cachedIds.mpr ⟨entry, hentry, hitem, by rw [← hvisited, ← same]; exact inWalk⟩
  · -- Conversely, every id the frontier walk enters or the cache holds behind a reached item is
    -- one the walk to the mints holds.
    intro member
    unfold knownIds at member
    rcases List.mem_append.mp member with member | member
    · obtain ⟨r, branch, body, metR, carrying, stopped, rfl⟩ := partListed _ member
      have metFull : Met scheme now (fun _ _ => false) starts r := metR.relax
      exact ((fullMet r metFull).2 branch body carrying).2 rfl
    · obtain ⟨f, fReached, inCache⟩ := List.mem_flatMap.mp member
      obtain ⟨entry, hentry, hitem, inEntry⟩ := mem_cachedIds.mp inCache
      exact entry_sound agree built' fullOk partOk hentry (hitem ▸ fReached) id inEntry

end equivalence


-- The walk to the terminal's frontier, with the cache's ids behind the items it reached, holds
-- exactly the ids of the walk to the mints, under the transaction hash binding only. Neither
-- archive is assumed honest and they may belong to different providers.
theorem frontier_walk_equivalence : FrontierWalkEquivalence walkToFrontier := by
  intro scheme now built fuel fuel' point cache starts full part binding fullOk partOk built'
  -- Content addressing: an id determines its body, whichever archive served it.
  have agree : BodiesAgree scheme := by
    intro first second id flag flag' body body' one two
    unfold checkedBody at one two
    split at one
    · cases one
    · rename_i servedOne hOne
      split at two
      · cases two
      · rename_i servedTwo hTwo
        split at one
        · rename_i hashOne
          split at two
          · rename_i hashTwo
            have bytes : servedOne.body = servedTwo.body := binding (hashOne.trans hashTwo.symm)
            split at one
            · cases one
            · rename_i bodyOne decOne
              split at two
              · cases two
              · rename_i bodyTwo decTwo
                rw [bytes] at decOne
                rw [decOne] at decTwo
                cases decTwo
                cases one
                cases two
                rfl
          · cases two
        · cases one
  exact equivalence_core agree built' fullOk
    (stop := fun id branch => decide ((id, branch) ∈ cache.map Prod.fst)) partOk
    (fun _ _ stopped => of_decide_eq_true stopped)



-- A point more than k positions below the tip of the canonical branch stays canonical after a
-- rollback of at most k points to any fork.
theorem certain_survives_rollback : CertainSurvivesRollback := by
  intro k depth fork chain point certain bounded
  obtain ⟨i, -, found, bound⟩ := certain
  have inside : i < (tip chain).length - depth := by omega
  have kept : ((tip chain).take ((tip chain).length - depth))[i]? = some point := by
    rw [List.getElem?_take_of_lt inside]
    exact found
  exact (rollback_canonical point depth fork chain).mpr (.inl (List.mem_of_getElem? kept))

theorem certain_item_survives_rollback : CertainItemSurvivesRollback := by
  intro k depth fork chain blockOf item certain bounded
  obtain ⟨point, found, certainPoint⟩ := certain
  exact ⟨point, found, certain_survives_rollback k depth fork chain point certainPoint bounded⟩

theorem reconcile_keeps_exactly_reached (cache : Cache) (walk : GraphWalk)
    (entry : FrontierItem × List Bytes) :
    entry ∈ reconcile cache walk ↔ entry ∈ cache ∧ entry.1 ∈ walk.reached := by
  unfold reconcile
  simp [List.mem_filter]

-- Reconciliation keeps only entries the walk reached, and the ids walked with the ids behind the
-- kept entries are exactly the ids of the walk to the mints.
theorem probable_reconciliation : ProbableReconciliation reconcile := by
  intro scheme now built fuel fuel' point cache starts full part binding fullOk partOk built'
  have equal := frontier_walk_equivalence scheme now built fuel fuel' point cache starts full part
    binding fullOk partOk built'
  -- The entries kept are exactly those of the cache whose item the walk reached.
  have kept : ∀ entry, entry ∈ reconcile cache part ↔ entry ∈ cache ∧ entry.1 ∈ part.reached := by
    intro entry
    unfold reconcile
    simp [List.mem_filter]
  refine ⟨fun entry member => ((kept entry).mp member).2, fun id => ?_⟩
  rw [equal id]
  unfold knownIds
  constructor
  · intro member
    rcases List.mem_append.mp member with member | member
    · exact .inl member
    · obtain ⟨f, fReached, inCache⟩ := List.mem_flatMap.mp member
      obtain ⟨entry, hentry, hitem, inEntry⟩ := mem_cachedIds.mp inCache
      exact .inr ⟨entry, (kept entry).mpr
        ⟨hentry, hitem ▸ fReached⟩, inEntry⟩
  · intro member
    rcases member with member | ⟨entry, keptEntry, inEntry⟩
    · exact List.mem_append_left _ member
    · obtain ⟨hentry, reached⟩ := (kept entry).mp keptEntry
      exact List.mem_append_right _ (List.mem_flatMap.mpr ⟨entry.1, reached,
        mem_cachedIds.mpr ⟨entry, hentry, rfl, inEntry⟩⟩)

end Lockness
