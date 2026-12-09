import Lockness.WindowsProofs
import Lockness.Counterexamples.WindowsRefutation

namespace Lockness.Tests.Windows
open Counterexamples.WindowsExamples

-- The endorsers of a point are the trusted keys of the windows that contain it, each once.
example : endorsers quorumPolicy agreeingWindows firstPoint = [keyA, keyB, keyC] := by decide
example : endorsers quorumPolicy laggingWindows thirdPoint = [keyA, keyB] := by decide
example : endorsers quorumPolicy singleWindows thirdPoint = [keyA] := by decide
-- An untrusted key's window never counts.
example : endorsers pairPolicy untrustedWindows secondPoint = [keyA] := by decide
example : endorsersOfAny untrustedWindows secondPoint = [keyA, keyU] := by decide
-- Two windows of one key are one key.
example : endorsers quorumPolicy duplicateWindows secondPoint = [keyA] := by decide
example : endorsers quorumPolicy duplicateWindows firstPoint = [keyA, keyB] := by decide
-- A point no window contains has no endorsers.
example : endorsers quorumPolicy agreeingWindows rivalPoint = [] := by decide

-- The view is the intersection under the agreement policy.
example : chainView quorumPolicy agreeingWindows = [firstPoint, secondPoint, thirdPoint] := by decide
example : chainView quorumPolicy laggingWindows = [firstPoint, secondPoint, thirdPoint] := by decide
example : chainView unanimousPolicy laggingWindows = [firstPoint, secondPoint] := by decide
example : chainView quorumPolicy singleWindows = [firstPoint, secondPoint] := by decide
example : chainView quorumPolicy disjointWindows = [] := by decide
example : chainView pairPolicy untrustedWindows = [firstPoint] := by decide
example : chainView quorumPolicy tieWindows = [firstPoint, thirdPoint, rivalPoint] := by decide
example : chainView quorumPolicy lowTieWindows = [firstPoint, lowRivalPoint, thirdPoint] := by decide
example : chainView quorumPolicy duplicateWindows = [firstPoint] := by decide
example : chainView quorumPolicy [] = [] := by decide
-- A trusted anchor that supplied no window cannot complete a unanimous set.
example : chainView unanimousPolicy missingWindows = [] := by decide
example : chainView quorumPolicy missingWindows = [firstPoint, secondPoint] := by decide

-- The newest common point is selected; distinct points at the newest slot are refused.
example : selectPoint quorumPolicy agreeingWindows = some thirdPoint := by decide
example : selectPoint quorumPolicy laggingWindows = some thirdPoint := by decide
example : selectPoint unanimousPolicy laggingWindows = some secondPoint := by decide
example : selectPoint quorumPolicy singleWindows = some secondPoint := by decide
example : selectPoint quorumPolicy disjointWindows = none := by decide
example : selectPoint pairPolicy untrustedWindows = some firstPoint := by decide
example : selectPoint quorumPolicy tieWindows = none := by decide
example : selectPoint quorumPolicy [] = none := by decide
-- A tie below the newest slot is irrelevant; one point published again and again is one point.
example : selectPoint quorumPolicy lowTieWindows = some thirdPoint := by decide
example : selectPoint quorumPolicy duplicateWindows = some firstPoint := by decide
-- Ties use full points: the same slot and block hash on another network is another point.
example : selectFrom (fun _ _ => [thirdPoint, { thirdPoint with network := [1] }]) quorumPolicy [] =
    none := by decide
example : selectFrom (fun _ _ => [thirdPoint, { thirdPoint with blockHash := [9] }]) quorumPolicy [] =
    none := by decide
example : selectFrom (fun _ _ => [thirdPoint, firstPoint, thirdPoint]) quorumPolicy [] =
    some thirdPoint := by decide
example : selectFrom (fun _ _ => [firstPoint]) quorumPolicy [] = some firstPoint := by decide
example : selectFrom (fun _ _ => []) quorumPolicy [] = none := by decide

-- The statements on their reachable premises.
example : ViewSound chainView := chain_view_sound
example : ViewComplete chainView := chain_view_complete
example : ViewNonEmpty chainView := chain_view_non_empty
example : ExactSelection chainView := select_exact chainView
example : NewestCommon chainView := select_newest_common chainView
example : QuorumExcludesSingle chainView := chain_view_quorum_excludes_single
example : (chainView quorumPolicy agreeingWindows).Nodup := chain_view_nodup _ _
example : (chainView quorumPolicy agreeingWindows).Nodup := by decide
example : (chainView quorumPolicy lowTieWindows).Nodup := by decide
example : AgreementMonotone quorumPolicy := quorum_policy_monotone
example : QuorumPolicy quorumPolicy := quorum_policy_quorum
example : CommonPrefixWithinWindows quorumPolicy agreeingWindows := ⟨firstPoint, by decide⟩
example : Candidate quorumPolicy quorumPolicy.trustedKeys.eraseDups := by decide
example : chainView quorumPolicy agreeingWindows ≠ [] ∧
    (selectFrom chainView quorumPolicy agreeingWindows = none ↔
      TieAtNewest (chainView quorumPolicy agreeingWindows)) :=
  chain_view_non_empty quorumPolicy agreeingWindows ⟨firstPoint, by decide⟩ quorum_policy_monotone
    (by decide)
-- The tie is reachable and refused, and not a tie of the one-point view.
example : TieAtNewest (chainView quorumPolicy tieWindows) := by decide
example : ¬ TieAtNewest (chainView quorumPolicy lowTieWindows) := by decide
-- A point only one trusted anchor publishes: reachable premises of quorum exclusion.
example : OnlyOneKey quorumPolicy singleWindows thirdPoint := by decide
example : OnlyOneKey quorumPolicy duplicateWindows secondPoint := by decide
example : ¬ OnlyOneKey quorumPolicy singleWindows secondPoint := by decide
-- Taking a window whose key is not trusted does not break quorum exclusion for the real view.
example : OnlyOneKey pairPolicy untrustedWindows secondPoint := by decide
example : secondPoint ∉ chainView pairPolicy untrustedWindows := by decide
-- A trusted anchor with no window breaks the common premise.
example : ¬ CommonPrefixWithinWindows quorumPolicy missingWindows := by
  rintro ⟨common, covered⟩
  obtain ⟨held, member, key, _⟩ := covered keyC (by decide)
  simp only [missingWindows, Counterexamples.WindowsExamples.window, List.mem_cons,
    List.not_mem_nil, or_false] at member
  rcases member with rfl | rfl <;> exact absurd key (by decide)

-- The counterexamples hold of the production view, not only of the alternatives.
example : ¬ ViewCompleteUnconditional chainView :=
  exactly_two_view_refutes_complete chainView (by decide)
example : ¬ AgreementMonotone exactlyTwoPolicy := exactly_two_not_monotone
example : ¬ QuorumExcludesSingle unionView := union_view_refutes_quorum
example : ¬ QuorumExcludesSingle unionView :=
  single_point_selected_refutes_quorum unionView quorumPolicy singleWindows thirdPoint
    quorum_policy_quorum (by decide) (by decide)
example : ¬ ViewSound unionView := union_view_refutes_sound
example : ¬ ViewSound untrustedView := untrusted_view_refutes_sound
example : ¬ QuorumExcludesSingle untrustedView := untrusted_view_refutes_quorum
-- The accepted set of the unconditional counterexample is real: the point is in the view as soon as
-- the agreement stays satisfied.
example : firstPoint ∈ chainView quorumPolicy agreeingWindows := by decide
example : firstPoint ∉ chainView exactlyTwoPolicy agreeingWindows := by decide
example : Candidate exactlyTwoPolicy [keyA, keyB] := by decide
example : firstPoint ∈ unionView quorumPolicy singleWindows := by decide

end Lockness.Tests.Windows
