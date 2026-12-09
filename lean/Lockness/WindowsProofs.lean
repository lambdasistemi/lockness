import Lockness.Windows

namespace Lockness

-- Every point of a list has a slot at most the newest slot of the list.
theorem slot_le_newest_slot (points : List Chainpoint) (point : Chainpoint)
    (member : point ∈ points) : point.slot ≤ newestSlot points := by
  induction points with
  | nil => cases member
  | cons head rest ih =>
    simp only [List.mem_cons] at member
    rcases member with rfl | inside
    · exact Nat.le_max_left _ _
    · exact Nat.le_trans (ih inside) (Nat.le_max_right _ _)

-- A non-empty list has a point at its newest slot.
theorem newest_slot_attained (points : List Chainpoint) (nonEmpty : points ≠ []) :
    ∃ point ∈ points, point.slot = newestSlot points := by
  induction points with
  | nil => exact absurd rfl nonEmpty
  | cons head rest ih =>
    by_cases larger : newestSlot rest ≤ head.slot
    · exact ⟨head, by simp, by simp only [newestSlot]; omega⟩
    · have restNonEmpty : rest ≠ [] := by
        rintro rfl
        simp [newestSlot] at larger
      obtain ⟨point, member, attained⟩ := ih restNonEmpty
      exact ⟨point, by simp [member], by simp only [newestSlot]; omega⟩

-- Erasing duplicates leaves a list without duplicates (the core library has no such lemma).
theorem nodup_erase_dups {α : Type} [BEq α] [LawfulBEq α] :
    ∀ (bound : Nat) (items : List α), items.length ≤ bound → items.eraseDups.Nodup
  | 0, items, small => by
    have empty : items = [] := List.length_eq_zero_iff.mp (Nat.le_zero.mp small)
    subst empty
    simp
  | _ + 1, [], _ => by simp
  | bound + 1, first :: rest, small => by
    rw [List.eraseDups_cons]
    refine List.nodup_cons.mpr ⟨?_, nodup_erase_dups bound _ ?_⟩
    · intro member
      rw [List.mem_eraseDups, List.mem_filter] at member
      simp at member
    · exact Nat.le_trans (List.length_filter_le _ _) (Nat.le_of_succ_le_succ small)

theorem erase_dups_nodup {α : Type} [BEq α] [LawfulBEq α] (items : List α) :
    items.eraseDups.Nodup :=
  nodup_erase_dups _ items (Nat.le_refl _)

-- The view lists each point once.
theorem chain_view_nodup (policy : Policy) (windows : List AnchorWindow) :
    (chainView policy windows).Nodup := by
  unfold chainView
  exact erase_dups_nodup _

-- A non-empty set of keys that publish a point gives a window that contains it.
theorem published_has_window (policy : Policy) (windows : List AnchorWindow) (point : Chainpoint)
    (keys : List Key) (nonEmpty : keys ≠ []) (published : PublishedBy policy windows point keys) :
    ∃ window ∈ windows, point ∈ window.points := by
  obtain ⟨key, keyMember⟩ := List.exists_mem_of_ne_nil keys nonEmpty
  obtain ⟨_, window, windowMember, _, pointMember⟩ := published key keyMember
  exact ⟨window, windowMember, pointMember⟩

-- Under a monotone agreement, the endorsers of a point form an accepted set when some accepted
-- set of trusted keys all publish it. This reads endorsers only, not the view.
theorem endorsers_accepted (policy : Policy) (windows : List AnchorWindow) (point : Chainpoint)
    (keys : List Key) (monotone : AgreementMonotone policy) (candidate : Candidate policy keys)
    (published : PublishedBy policy windows point keys) :
    Candidate policy (endorsers policy windows point) := by
  obtain ⟨nonEmpty, distinct, accepted⟩ := candidate
  have covers : ∀ key ∈ keys, key ∈ endorsers policy windows point := by
    intro key keyMember
    obtain ⟨trusted, window, windowMember, rfl, pointMember⟩ := published key keyMember
    simp only [endorsers, List.mem_filter, List.mem_eraseDups, List.mem_map,
      decide_eq_true_eq]
    exact ⟨⟨window, ⟨windowMember, pointMember⟩, rfl⟩, trusted⟩
  obtain ⟨key, keyMember⟩ := List.exists_mem_of_ne_nil keys nonEmpty
  have present : endorsers policy windows point ≠ [] := by
    intro empty
    have := covers key keyMember
    rw [empty] at this
    cases this
  have endorsersDistinct : (endorsers policy windows point).Nodup := by
    unfold endorsers
    exact List.Pairwise.filter _ (erase_dups_nodup _)
  exact ⟨present, endorsersDistinct, monotone keys _ distinct endorsersDistinct covers accepted⟩

-- Every endorser of a point is trusted and has a window that contains it. This reads endorsers
-- only, not the view.
theorem endorsers_published (policy : Policy) (windows : List AnchorWindow) (point : Chainpoint) :
    PublishedBy policy windows point (endorsers policy windows point) := by
  intro key keyMember
  simp only [endorsers, List.mem_filter, List.mem_eraseDups, List.mem_map,
    decide_eq_true_eq] at keyMember
  obtain ⟨⟨window, ⟨windowMember, pointMember⟩, rfl⟩, trusted⟩ := keyMember
  exact ⟨trusted, window, windowMember, rfl, pointMember⟩

-- view-sound: read from chainView inside this proof, not from a helper.
theorem chain_view_sound : ViewSound chainView := by
  intro policy windows point member
  simp only [chainView, List.mem_eraseDups, List.mem_filter, List.mem_flatMap,
    decide_eq_true_eq] at member
  refine ⟨endorsers policy windows point, member.2, ?_⟩
  intro key keyMember
  simp only [endorsers, List.mem_filter, List.mem_eraseDups, List.mem_map,
    decide_eq_true_eq] at keyMember
  obtain ⟨⟨window, ⟨windowMember, pointMember⟩, rfl⟩, trusted⟩ := keyMember
  exact ⟨trusted, window, windowMember, rfl, pointMember⟩

-- view-complete, under a monotone agreement policy: the view is read from chainView inside this
-- proof.
theorem chain_view_complete : ViewComplete chainView := by
  intro policy windows point keys monotone candidate published
  obtain ⟨window, windowMember, pointMember⟩ :=
    published_has_window policy windows point keys candidate.1 published
  have accepted := endorsers_accepted policy windows point keys monotone candidate published
  simp only [chainView, List.mem_eraseDups, List.mem_filter, List.mem_flatMap,
    decide_eq_true_eq]
  exact ⟨⟨window, windowMember, pointMember⟩, accepted⟩

-- The exact selection condition holds of every view: the selection of a non-empty view fails
-- exactly on two distinct points at the greatest slot.
theorem select_exact (view : Policy → List AnchorWindow → List Chainpoint) :
    ExactSelection view := by
  intro policy windows nonEmpty
  simp only [selectFrom]
  generalize view policy windows = points at nonEmpty ⊢
  obtain ⟨top, topMember, topSlot⟩ := newest_slot_attained points nonEmpty
  have newest : ∀ point ∈ points, point.slot ≤ newestSlot points :=
    slot_le_newest_slot points
  have atNewest : ∀ point, point ∈ (points.filter fun point =>
      decide (point.slot = newestSlot points)).eraseDups ↔
      point ∈ points ∧ point.slot = newestSlot points := by
    intro point
    simp [List.mem_eraseDups, List.mem_filter]
  have distinct := erase_dups_nodup (points.filter fun point =>
      decide (point.slot = newestSlot points))
  generalize (points.filter fun point => decide (point.slot = newestSlot points)).eraseDups =
    newestPoints at atNewest distinct ⊢
  match newestPoints, atNewest, distinct with
  | [], atNewest, _ => exact absurd ((atNewest top).mpr ⟨topMember, topSlot⟩) (by simp)
  | [only], atNewest, _ =>
    constructor
    · intro refused
      cases refused
    · rintro ⟨first, firstMember, second, secondMember, different, sameSlot, newestFirst⟩
      have firstSlot : first.slot = newestSlot points :=
        Nat.le_antisymm (newest first firstMember) (topSlot ▸ newestFirst top topMember)
      have secondSlot : second.slot = newestSlot points := sameSlot ▸ firstSlot
      have firstOnly := List.mem_singleton.mp ((atNewest first).mpr ⟨firstMember, firstSlot⟩)
      have secondOnly := List.mem_singleton.mp ((atNewest second).mpr ⟨secondMember, secondSlot⟩)
      exact absurd (firstOnly.trans secondOnly.symm) different
  | first :: second :: rest, atNewest, distinct =>
    refine ⟨fun _ => ?_, fun _ => rfl⟩
    have firstSlot := ((atNewest first).mp (by simp)).2
    have secondSlot := ((atNewest second).mp (by simp)).2
    refine ⟨first, ((atNewest first).mp (by simp)).1, second,
      ((atNewest second).mp (by simp)).1, ?_, firstSlot.trans secondSlot.symm,
      fun other otherMember => ?_⟩
    · intro same
      exact (List.nodup_cons.mp distinct).1 (by simp [same])
    · exact firstSlot ▸ newest other otherMember

-- view-non-empty: the view is read from chainView inside this proof.
theorem chain_view_non_empty : ViewNonEmpty chainView := by
  intro policy windows common monotone candidate
  obtain ⟨point, covered⟩ := common
  have published : PublishedBy policy windows point policy.trustedKeys.eraseDups := by
    intro key keyMember
    rw [List.mem_eraseDups] at keyMember
    exact ⟨keyMember, covered key keyMember⟩
  obtain ⟨window, windowMember, pointMember⟩ :=
    published_has_window policy windows point _ candidate.1 published
  have accepted := endorsers_accepted policy windows point _ monotone candidate published
  have member : point ∈ chainView policy windows := by
    simp only [chainView, List.mem_eraseDups, List.mem_filter, List.mem_flatMap,
      decide_eq_true_eq]
    exact ⟨⟨window, windowMember, pointMember⟩, accepted⟩
  have nonEmpty : chainView policy windows ≠ [] := by
    intro empty
    rw [empty] at member
    cases member
  exact ⟨nonEmpty, select_exact chainView policy windows nonEmpty⟩

-- newest-common holds of every view: the selected point has the newest slot of the view.
theorem select_newest_common (view : Policy → List AnchorWindow → List Chainpoint) :
    NewestCommon view := by
  intro policy windows point selected
  simp only [selectFrom] at selected
  split at selected
  · rename_i chosen only
    cases selected
    have inside : point ∈ (view policy windows).filter
        (fun candidate => decide (candidate.slot = newestSlot (view policy windows))) := by
      rw [← List.mem_eraseDups, only]; simp
    simp only [List.mem_filter, decide_eq_true_eq] at inside
    refine ⟨inside.1, fun other otherMember => ?_⟩
    rw [inside.2]
    exact slot_le_newest_slot _ other otherMember
  · cases selected

-- quorum-excludes-single: the view is read from chainView inside this proof.
theorem chain_view_quorum_excludes_single : QuorumExcludesSingle chainView := by
  intro policy windows point quorum only
  have outside : point ∉ chainView policy windows := by
    intro member
    simp only [chainView, List.mem_eraseDups, List.mem_filter, List.mem_flatMap,
      decide_eq_true_eq] at member
    obtain ⟨nonEmpty, distinct, accepted⟩ := member.2
    have short := only_one_key_short policy windows point _ only
      (endorsers_published policy windows point) distinct
    exact absurd (accepted.symm.trans (quorum _ short)) (by decide)
  exact ⟨outside, fun selected =>
    outside (select_newest_common chainView policy windows point selected).1⟩

end Lockness
