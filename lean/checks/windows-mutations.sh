#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
scratch=$(mktemp -d "$PWD/.lake/windows-mutations.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
mkdir -p "$scratch/Lockness/Counterexamples" "$scratch/Lockness/Sim"
cp -R .lake/build/lib/lean/Lockness/. "$scratch/Lockness/"
export LEAN_PATH="$scratch:$PWD/.lake/build/lib/lean${LEAN_PATH:+:$LEAN_PATH}"
stage() {
  printf 'STAGE command='; printf '%q ' "$@"; printf '\n'
  local result=0
  "$@" || result=$?
  printf 'STAGE exit=%s\n' "$result"
  return "$result"
}
# Mutate the windows source once, prove the edit applied, then recompile every dependent of the
# source so no stale unmutated model can be used. The repository's sources are never edited: the
# mutant lives in the scratch copy.
mutate() {
  local file=Lockness/Windows.lean before=$1 after=$2
  [[ $(grep -oF "$before" "$file" | wc -l) = 1 ]] || {
    echo "mutation location not unique: $before" >&2; exit 1;
  }
  local source
  source=$(cat "$file")
  printf '%s\n' "${source/"$before"/"$after"}" > "$scratch/Windows.lean"
  ! cmp -s "$file" "$scratch/Windows.lean" || { echo 'mutation did not apply' >&2; exit 1; }
  [[ $(grep -oF "$after" "$scratch/Windows.lean" | wc -l) = 1 ]] || {
    echo "mutation text not present once: $after" >&2; exit 1;
  }
  sha256sum "$file" "$scratch/Windows.lean"
  # Start every mutant from the unmutated model, then compile the mutated source.
  cp .lake/build/lib/lean/Lockness/Windows.olean "$scratch/Lockness/Windows.olean"
  stage lean -o "$scratch/Lockness/Windows.olean" "$scratch/Windows.lean"
  stage lean -o "$scratch/Lockness/Counterexamples/WindowsFixtures.olean" Lockness/Counterexamples/WindowsFixtures.lean
  stage lean -o "$scratch/Lockness/Counterexamples/WindowsRefutation.olean" Lockness/Counterexamples/WindowsRefutation.lean
  stage lean -o "$scratch/Lockness/Sim/Windows.olean" Lockness/Sim/Windows.lean
}
# Back to the unmutated production, for the controls that run against it.
restore() {
  cp .lake/build/lib/lean/Lockness/Windows.olean "$scratch/Lockness/Windows.olean"
  cp .lake/build/lib/lean/Lockness/Counterexamples/WindowsFixtures.olean "$scratch/Lockness/Counterexamples/WindowsFixtures.olean"
  cp .lake/build/lib/lean/Lockness/Counterexamples/WindowsRefutation.olean "$scratch/Lockness/Counterexamples/WindowsRefutation.olean"
  cp .lake/build/lib/lean/Lockness/Sim/Windows.olean "$scratch/Lockness/Sim/Windows.olean"
}
write_witness() {
  printf 'import Lockness.Counterexamples.WindowsRefutation\nopen Lockness Lockness.Counterexamples Lockness.Counterexamples.WindowsExamples\n%s\n' "$1" > "$scratch/Witness.lean"
  sha256sum "$scratch/Witness.lean"
}
# The compiled witness executes against the mutant: acceptance by evaluation, then the
# constructive refutation of the unchanged guarantee. No declaration it prints rests on sorryAx.
witness() {
  write_witness "$1"
  stage lean "$scratch/Witness.lean" > "$scratch/witness.log" 2>&1 || {
    cat "$scratch/witness.log"; echo 'witness does not compile on the mutant' >&2; exit 1;
  }
  cat "$scratch/witness.log"
  grep -qF 'depends on axioms' "$scratch/witness.log" || { echo 'witness prints no axiom check' >&2; exit 1; }
  ! grep -qF sorryAx "$scratch/witness.log" || { echo 'witness rests on sorryAx' >&2; exit 1; }
}
# The same witness, run against the unmutated production, must be rejected by evaluation: it can
# fail. A witness that also compiles there would show nothing about the mutant.
production_rejects() {
  restore
  write_witness "$1"
  if stage lean "$scratch/Witness.lean" > "$scratch/production.log" 2>&1; then
    echo 'witness also holds on the unmutated production' >&2; exit 1
  fi
  cat "$scratch/production.log"
  grep -qF 'Tactic `decide` proved that the proposition' "$scratch/production.log" || {
    echo 'witness control failed for setup instead of evaluation' >&2; exit 1;
  }
  echo 'WITNESS-CONTROL production rejects the mutant witness by evaluation'
}
# The axiom check itself can report a hole: a declaration resting on sorry must be named.
axiom_check_reports_holes() {
  printf 'theorem hole : True := by sorry\n#print axioms hole\n' > "$scratch/Hole.lean"
  stage lean "$scratch/Hole.lean" > "$scratch/hole.log" 2>&1 || true
  cat "$scratch/hole.log"
  grep -qF sorryAx "$scratch/hole.log" || { echo 'axiom check cannot see sorry' >&2; exit 1; }
  echo 'AXIOM-CONTROL the axiom check names sorryAx for a declaration that uses sorry'
}
# The unchanged proof must fail, with an error inside the named theorem's own lines.
unchanged_proof_fails() {
  local theorem=$1 first last line
  first=$(grep -n "^theorem $theorem " Lockness/WindowsProofs.lean | cut -d: -f1)
  [[ $(grep -c "^theorem $theorem " Lockness/WindowsProofs.lean) = 1 ]] || {
    echo "theorem not found once: $theorem" >&2; exit 1;
  }
  last=
  while read -r line; do
    if (( line > first )); then last=$((line - 1)); break; fi
  done < <(grep -nE '^(theorem|end) ' Lockness/WindowsProofs.lean | cut -d: -f1)
  [[ -n $last ]] || { echo "no end of theorem: $theorem" >&2; exit 1; }
  if stage lean Lockness/WindowsProofs.lean > "$scratch/failed-proof.log" 2>&1; then
    echo "unchanged windows proof survived the mutation: $theorem" >&2; exit 1
  fi
  cat "$scratch/failed-proof.log"
  while read -r line; do
    if (( line >= first && line <= last )); then
      echo "UNCHANGED-PROOF-REJECTED theorem=$theorem lines=$first-$last error-line=$line"
      return 0
    fi
  done < <(grep -oE 'WindowsProofs\.lean:[0-9]+:[0-9]+: error' "$scratch/failed-proof.log" | cut -d: -f2)
  echo "no error inside $theorem (lines $first-$last); failure was elsewhere" >&2; exit 1
}
# The unchanged proof compiles against the unmutated production: the failure above is the mutant's.
unchanged_proof_holds() {
  restore
  stage lean Lockness/WindowsProofs.lean > "$scratch/proof.log" 2>&1 || {
    cat "$scratch/proof.log"; echo 'unchanged windows proof fails on the unmutated production' >&2; exit 1;
  }
  cat "$scratch/proof.log"
  ! grep -qF 'declaration uses `sorry`' "$scratch/proof.log" || {
    echo 'unchanged windows proof rests on sorry' >&2; exit 1;
  }
  echo "UNCHANGED-PROOF-ACCEPTED on the unmutated production"
}
# The real scenario asserts its outcome, so the mutant must make it report an unexpected one.
scenario_fails() {
  if stage lean --run Main.lean anchors "$1" > "$scratch/simulator.log" 2>&1; then
    echo "anchors scenario accepted the mutant: $1" >&2; exit 1
  fi
  cat "$scratch/simulator.log"
  grep -qF 'unexpected anchors outcome:' "$scratch/simulator.log" || {
    echo 'anchors scenario control failed before its outcome assertion' >&2; exit 1;
  }
  echo "ANCHORS-SCENARIO-CONTROL scenario=$1 changed outcome rejected"
}
# The scenario passes on the unmutated production, so the failure above is the mutant's.
scenario_holds() {
  restore
  stage lean --run Main.lean anchors "$1" > "$scratch/simulator.log" 2>&1 || {
    cat "$scratch/simulator.log"; echo "scenario failed on the unmutated production: $1" >&2; exit 1;
  }
  echo "ANCHORS-SCENARIO-ACCEPTED scenario=$1 on the unmutated production"
}
# An unknown or missing scenario is a usage failure, never an accepted outcome.
usage_control() {
  local result=0
  stage lean --run Main.lean anchors "$@" > "$scratch/usage.log" 2>&1 || result=$?
  cat "$scratch/usage.log"
  [[ $result = 64 ]] || { echo "expected usage64, got $result" >&2; exit 1; }
  echo "ANCHORS-USAGE-CONTROL exit=$result args=$*"
}
usage_control unknown
usage_control
axiom_check_reports_holes

# M1: the trusted-key filter removed from the endorsers of a point.
M1='example : secondPoint ∈ chainView pairPolicy untrustedWindows := by decide
theorem m1_refutes : ¬ ViewSound chainView :=
  single_point_in_view_refutes_sound chainView pairPolicy untrustedWindows secondPoint
    pair_policy_quorum (by decide) (by decide)
theorem m1_refutes_quorum : ¬ QuorumExcludesSingle chainView :=
  single_point_in_view_refutes_quorum chainView pairPolicy untrustedWindows secondPoint
    pair_policy_quorum (by decide) (by decide)
#print axioms single_point_in_view_refutes_sound
#print axioms m1_refutes
#print axioms m1_refutes_quorum'
unchanged_proof_holds
scenario_holds untrusted-window
production_rejects "$M1"
mutate 'published.filter fun key => decide (key ∈ policy.trustedKeys)' 'published.filter fun _ => true'
witness "$M1"
echo 'WINDOWS-MUTATION trusted-filter-removed: compiled production mutant counts the untrusted key'"'"'s window, so a point no accepted set of trusted keys publishes is in the view; unchanged ViewSound and QuorumExcludesSingle constructively false'
unchanged_proof_fails chain_view_sound
scenario_fails untrusted-window

# M2: the candidate check replaced by "some window contains the point".
M2='example : thirdPoint ∈ chainView quorumPolicy singleWindows := by decide
example : chainView quorumPolicy disjointWindows = [firstPoint, secondPoint, thirdPoint] := by decide
theorem m2_refutes : ¬ QuorumExcludesSingle chainView :=
  single_point_in_view_refutes_quorum chainView quorumPolicy singleWindows thirdPoint
    quorum_policy_quorum (by decide) (by decide)
theorem m2_refutes_sound : ¬ ViewSound chainView :=
  single_point_in_view_refutes_sound chainView quorumPolicy singleWindows thirdPoint
    quorum_policy_quorum (by decide) (by decide)
#print axioms m2_refutes
#print axioms m2_refutes_sound'
scenario_holds single-publisher-quorum
scenario_holds disjoint-windows
production_rejects "$M2"
mutate 'decide (Candidate policy (endorsers policy windows point))' 'decide (∃ window ∈ windows, point ∈ window.points)'
witness "$M2"
echo 'WINDOWS-MUTATION candidate-check-replaced: compiled production mutant takes the union of the windows, so a point only one anchor publishes is in the view and is selected under a quorum policy; unchanged QuorumExcludesSingle and ViewSound constructively false'
unchanged_proof_fails chain_view_quorum_excludes_single
scenario_fails single-publisher-quorum
scenario_fails disjoint-windows

# M3: selection by the first point of the view instead of the greatest slot.
M3='example : selectPoint quorumPolicy agreeingWindows = some firstPoint := by decide
theorem m3_refutes : ¬ NewestCommon chainView :=
  older_selection_refutes_newest chainView quorumPolicy agreeingWindows firstPoint thirdPoint
    (by decide) (by decide) (by decide)
#print axioms m3_refutes'
scenario_holds agreeing
scenario_holds lagging-anchor
production_rejects "$M3"
mutate 'decide (point.slot = newestSlot points)' 'decide (point.slot = (points.head?.map Chainpoint.slot).getD 0)'
witness "$M3"
echo 'WINDOWS-MUTATION first-point-selected: compiled production mutant selects the first point of the view although a newer one is in it; unchanged NewestCommon constructively false'
unchanged_proof_fails select_newest_common
scenario_fails agreeing
scenario_fails lagging-anchor

# M4: the view drops an agreed point, the newest one.
M4='example : chainView quorumPolicy commonWindows = [] := by decide
example : chainView quorumPolicy agreeingWindows = [firstPoint, secondPoint] := by decide
theorem m4_refutes_complete : ¬ ViewComplete chainView :=
  missing_point_refutes_complete chainView quorumPolicy agreeingWindows thirdPoint
    [keyA, keyB, keyC] quorum_policy_monotone (by decide) (by decide) (by decide)
theorem m4_refutes_non_empty : ¬ ViewNonEmpty chainView :=
  empty_view_refutes_non_empty chainView quorumPolicy commonWindows ⟨firstPoint, by decide⟩
    quorum_policy_monotone (by decide) (by decide)
#print axioms m4_refutes_complete
#print axioms m4_refutes_non_empty'
scenario_holds agreeing
production_rejects "$M4"
mutate 'decide (Candidate policy (endorsers policy windows point))).eraseDups' 'decide (Candidate policy (endorsers policy windows point))).eraseDups.dropLast'
witness "$M4"
echo 'WINDOWS-MUTATION agreed-point-dropped: compiled production mutant drops the newest agreed point from the view, so a point every trusted anchor publishes is missing and the view is empty; unchanged ViewComplete and ViewNonEmpty constructively false'
unchanged_proof_fails chain_view_complete
unchanged_proof_fails chain_view_non_empty
scenario_fails agreeing

# M5: a selector that always refuses.
M5='example : selectPoint quorumPolicy agreeingWindows = none := by decide
theorem m5_refutes : ¬ ExactSelection chainView :=
  refusal_without_tie_refutes_exact chainView quorumPolicy agreeingWindows (by decide)
    (by decide) (by decide)
theorem m5_refutes_non_empty : ¬ ViewNonEmpty chainView :=
  refusal_refutes_non_empty chainView quorumPolicy commonWindows ⟨firstPoint, by decide⟩
    quorum_policy_monotone (by decide) (by decide) (by decide)
#print axioms m5_refutes
#print axioms m5_refutes_non_empty'
scenario_holds agreeing
scenario_holds tie
production_rejects "$M5"
mutate '| [point] => some point' '| [_] => none'
witness "$M5"
echo 'WINDOWS-MUTATION always-refusing-selector: compiled production mutant refuses a view with one newest point; unchanged ExactSelection constructively false'
unchanged_proof_fails select_exact
scenario_fails agreeing

# M6: the deduplication removed from the view: a point every anchor publishes is listed once per window.
M6='example : chainView quorumPolicy agreeingWindows = [firstPoint, secondPoint, thirdPoint, firstPoint, secondPoint, thirdPoint, firstPoint, secondPoint, thirdPoint] := by decide
theorem m6_refutes : ¬ ∀ (policy : Policy) (windows : List AnchorWindow), (chainView policy windows).Nodup :=
  fun nodup => absurd (nodup quorumPolicy agreeingWindows) (by decide)
#print axioms m6_refutes'
scenario_holds agreeing
production_rejects "$M6"
mutate 'decide (Candidate policy (endorsers policy windows point))).eraseDups' 'decide (Candidate policy (endorsers policy windows point)))'
witness "$M6"
echo 'WINDOWS-MUTATION deduplication-removed: compiled production mutant lists a point published by three anchors three times; the unchanged statement that the view lists each point once is constructively false'
unchanged_proof_fails chain_view_nodup
scenario_fails agreeing
