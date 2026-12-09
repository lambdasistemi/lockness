import Lockness.Counterexamples.WindowsFixtures

namespace Lockness.Counterexamples.WindowsExamples

-- The refutations below hold of any view, so a compiled copy of the production source can use
-- them too.

-- A point only one trusted key publishes, found in the view, refutes quorum exclusion.
theorem single_point_in_view_refutes_quorum
    (view : Policy → List AnchorWindow → List Chainpoint) (policy : Policy)
    (windows : List AnchorWindow) (point : Chainpoint) (quorum : QuorumPolicy policy)
    (only : OnlyOneKey policy windows point) (member : point ∈ view policy windows) :
    ¬ QuorumExcludesSingle view :=
  fun excluded => (excluded policy windows point quorum only).1 member

-- The same point, selected.
theorem single_point_selected_refutes_quorum
    (view : Policy → List AnchorWindow → List Chainpoint) (policy : Policy)
    (windows : List AnchorWindow) (point : Chainpoint) (quorum : QuorumPolicy policy)
    (only : OnlyOneKey policy windows point) (selected : selectFrom view policy windows = some point) :
    ¬ QuorumExcludesSingle view :=
  fun excluded => (excluded policy windows point quorum only).2 selected

-- Under a quorum policy no set of trusted keys that all publish it is accepted, so the view
-- is not sound.
theorem single_point_in_view_refutes_sound
    (view : Policy → List AnchorWindow → List Chainpoint) (policy : Policy)
    (windows : List AnchorWindow) (point : Chainpoint) (quorum : QuorumPolicy policy)
    (only : OnlyOneKey policy windows point) (member : point ∈ view policy windows) :
    ¬ ViewSound view := by
  intro sound
  obtain ⟨keys, candidate, published⟩ := sound policy windows point member
  have short := only_one_key_short policy windows point keys only published candidate.2.1
  exact absurd (candidate.2.2.symm.trans (quorum keys short)) (by decide)

-- A point an accepted set publishes, missing from the view.
theorem missing_point_refutes_unconditional
    (view : Policy → List AnchorWindow → List Chainpoint) (policy : Policy)
    (windows : List AnchorWindow) (point : Chainpoint) (keys : List Key)
    (candidate : Candidate policy keys) (published : PublishedBy policy windows point keys)
    (missing : point ∉ view policy windows) : ¬ ViewCompleteUnconditional view :=
  fun complete => missing (complete policy windows point keys candidate published)

theorem missing_point_refutes_complete
    (view : Policy → List AnchorWindow → List Chainpoint) (policy : Policy)
    (windows : List AnchorWindow) (point : Chainpoint) (keys : List Key)
    (monotone : AgreementMonotone policy) (candidate : Candidate policy keys)
    (published : PublishedBy policy windows point keys) (missing : point ∉ view policy windows) :
    ¬ ViewComplete view :=
  fun complete => missing (complete policy windows point keys monotone candidate published)

-- An empty view under the premises of view-non-empty.
theorem empty_view_refutes_non_empty
    (view : Policy → List AnchorWindow → List Chainpoint) (policy : Policy)
    (windows : List AnchorWindow) (common : CommonPrefixWithinWindows policy windows)
    (monotone : AgreementMonotone policy)
    (candidate : Candidate policy policy.trustedKeys.eraseDups)
    (empty : view policy windows = []) : ¬ ViewNonEmpty view :=
  fun nonEmpty => (nonEmpty policy windows common monotone candidate).1 empty

-- A selection older than a point of the view.
theorem older_selection_refutes_newest
    (view : Policy → List AnchorWindow → List Chainpoint) (policy : Policy)
    (windows : List AnchorWindow) (point newer : Chainpoint)
    (selected : selectFrom view policy windows = some point) (member : newer ∈ view policy windows)
    (older : point.slot < newer.slot) : ¬ NewestCommon view :=
  fun newest => Nat.lt_irrefl _ (Nat.lt_of_lt_of_le older
    ((newest policy windows point selected).2 newer member))

-- A selection that refuses a view with one newest point.
theorem refusal_without_tie_refutes_exact
    (view : Policy → List AnchorWindow → List Chainpoint) (policy : Policy)
    (windows : List AnchorWindow) (nonEmpty : view policy windows ≠ [])
    (refused : selectFrom view policy windows = none) (noTie : ¬ TieAtNewest (view policy windows)) :
    ¬ ExactSelection view :=
  fun exact => noTie ((exact policy windows nonEmpty).mp refused)

-- A refused selection of a view without a tie, under the premises of view-non-empty.
theorem refusal_refutes_non_empty
    (view : Policy → List AnchorWindow → List Chainpoint) (policy : Policy)
    (windows : List AnchorWindow) (common : CommonPrefixWithinWindows policy windows)
    (monotone : AgreementMonotone policy)
    (candidate : Candidate policy policy.trustedKeys.eraseDups)
    (refused : selectFrom view policy windows = none) (noTie : ¬ TieAtNewest (view policy windows)) :
    ¬ ViewNonEmpty view :=
  fun nonEmpty => noTie ((nonEmpty policy windows common monotone candidate).2.mp refused)

-- The policies of the fixtures: two distinct keys are a quorum and stay one when keys are added.
theorem quorum_policy_quorum : QuorumPolicy quorumPolicy := by
  intro keys short
  match keys, short with
  | [], _ => simp [quorumPolicy]
  | [_], _ => simp [quorumPolicy]

theorem quorum_policy_monotone : AgreementMonotone quorumPolicy := by
  intro keys keys' _ _ subset agreed
  simp only [quorumPolicy, decide_eq_true_eq] at agreed ⊢
  obtain ⟨left, leftMember, right, rightMember, distinct⟩ := agreed
  exact ⟨left, subset leftMember, right, subset rightMember, distinct⟩

theorem pair_policy_quorum : QuorumPolicy pairPolicy := quorum_policy_quorum

-- union-view: the union of the windows selects a point only one anchor published.
theorem union_view_refutes_quorum : ¬ QuorumExcludesSingle unionView :=
  single_point_in_view_refutes_quorum unionView quorumPolicy singleWindows thirdPoint
    quorum_policy_quorum (by decide) (by decide)

theorem union_view_refutes_sound : ¬ ViewSound unionView :=
  single_point_in_view_refutes_sound unionView quorumPolicy singleWindows thirdPoint
    quorum_policy_quorum (by decide) (by decide)

-- untrusted-window: counting a window whose key is not trusted puts a point in the view that no
-- set of trusted keys endorses.
theorem untrusted_view_refutes_sound : ¬ ViewSound untrustedView :=
  single_point_in_view_refutes_sound untrustedView pairPolicy untrustedWindows secondPoint
    pair_policy_quorum (by decide) (by decide)

theorem untrusted_view_refutes_quorum : ¬ QuorumExcludesSingle untrustedView :=
  single_point_in_view_refutes_quorum untrustedView pairPolicy untrustedWindows secondPoint
    pair_policy_quorum (by decide) (by decide)

-- unconditional-complete: an agreement that accepts exactly two keys is not monotone. The view of
-- the production source dropping a point two keys publish when a third key publishes it too is
-- evaluated in Tests.Windows, not here, so that this module compiles against a mutated copy.
theorem exactly_two_not_monotone : ¬ AgreementMonotone exactlyTwoPolicy := by
  intro monotone
  have accepted := monotone [keyA, keyB] [keyA, keyB, keyC] (by decide) (by decide) (by decide) (by decide)
  exact absurd accepted (by decide)

-- Any view that leaves the first point out of the exactly-two policy refutes the unconditional
-- statement: all three anchors publish it, two of them are an accepted set, and the view of
-- three is not accepted. Tests.Windows applies it to the production view.
theorem exactly_two_view_refutes_complete
    (view : Policy → List AnchorWindow → List Chainpoint)
    (missing : firstPoint ∉ view exactlyTwoPolicy agreeingWindows) :
    ¬ ViewCompleteUnconditional view :=
  missing_point_refutes_unconditional view exactlyTwoPolicy agreeingWindows firstPoint
    [keyA, keyB] (by decide) (by decide) missing

end Lockness.Counterexamples.WindowsExamples
