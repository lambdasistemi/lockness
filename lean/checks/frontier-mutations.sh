#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
scratch=$(mktemp -d "$PWD/.lake/frontier-mutations.XXXXXX")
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
# Mutate a production source once (the frontier source, or the lineage source whose link check the
# frontier walk shares), prove the edit applied, then recompile every frontier dependent so no
# stale unmutated model can be used. The repository's sources are never edited: the mutant lives
# in the scratch copy.
mutate() {
  local file=$1 before=$2 after=$3 name
  name=$(basename "$file")
  [[ $(grep -oF "$before" "$file" | wc -l) = 1 ]] || {
    echo "mutation location not unique: $before" >&2; exit 1;
  }
  local source
  source=$(cat "$file")
  printf '%s\n' "${source/"$before"/"$after"}" > "$scratch/$name"
  ! cmp -s "$file" "$scratch/$name" || { echo 'mutation did not apply' >&2; exit 1; }
  [[ $(grep -oF "$after" "$scratch/$name" | wc -l) = 1 ]] || {
    echo "mutation text not present once: $after" >&2; exit 1;
  }
  sha256sum "$file" "$scratch/$name"
  # Start every mutant from the unmutated frontier model, then compile the mutated source.
  cp .lake/build/lib/lean/Lockness/Lineage.olean "$scratch/Lockness/Lineage.olean"
  cp .lake/build/lib/lean/Lockness/Frontier.olean "$scratch/Lockness/Frontier.olean"
  if [[ $name = Lineage.lean ]]; then
    stage lean -o "$scratch/Lockness/Lineage.olean" "$scratch/$name"
    stage lean -o "$scratch/Lockness/Frontier.olean" Lockness/Frontier.lean
  else
    stage lean -o "$scratch/Lockness/Frontier.olean" "$scratch/$name"
  fi
  stage lean -o "$scratch/Lockness/Counterexamples/FrontierFixtures.olean" Lockness/Counterexamples/FrontierFixtures.lean
  stage lean -o "$scratch/Lockness/Counterexamples/FrontierRefutation.olean" Lockness/Counterexamples/FrontierRefutation.lean
  stage lean -o "$scratch/Lockness/Sim/Frontier.olean" Lockness/Sim/Frontier.lean
}
# The compiled witness executes against the mutant: acceptance by evaluation, then the
# constructive refutation of the unchanged guarantee.
witness() {
  printf 'import Lockness.Counterexamples.FrontierRefutation\nopen Lockness Lockness.Counterexamples Lockness.Counterexamples.AppExamples Lockness.Counterexamples.FrontierExamples\n%s\n' "$1" > "$scratch/Witness.lean"
  sha256sum "$scratch/Witness.lean"
  stage lean "$scratch/Witness.lean"
}
# The unchanged proof must fail, with an error inside the named theorem's own lines.
unchanged_proof_fails() {
  local theorem=$1 first last line
  first=$(grep -n "^theorem $theorem " Lockness/FrontierProofs.lean | cut -d: -f1)
  [[ $(grep -c "^theorem $theorem " Lockness/FrontierProofs.lean) = 1 ]] || {
    echo "theorem not found once: $theorem" >&2; exit 1;
  }
  last=
  while read -r line; do
    if (( line > first )); then last=$((line - 1)); break; fi
  done < <(grep -nE '^(theorem|end) ' Lockness/FrontierProofs.lean | cut -d: -f1)
  [[ -n $last ]] || { echo "no end of theorem: $theorem" >&2; exit 1; }
  if stage lean Lockness/FrontierProofs.lean > "$scratch/failed-proof.log" 2>&1; then
    echo "unchanged frontier proof survived the mutation: $theorem" >&2; exit 1
  fi
  cat "$scratch/failed-proof.log"
  while read -r line; do
    if (( line >= first && line <= last )); then
      echo "UNCHANGED-PROOF-REJECTED theorem=$theorem lines=$first-$last error-line=$line"
      return 0
    fi
  done < <(grep -oE 'FrontierProofs\.lean:[0-9]+:[0-9]+: error' "$scratch/failed-proof.log" | cut -d: -f2)
  echo "no error inside $theorem (lines $first-$last); failure was elsewhere" >&2; exit 1
}
# The real scenario asserts its outcome, so the mutant must make it report an unexpected one.
scenario_fails() {
  if stage lean --run Main.lean frontier "$1" > "$scratch/simulator.log" 2>&1; then
    echo "frontier scenario accepted the mutant: $1" >&2; exit 1
  fi
  cat "$scratch/simulator.log"
  grep -qF 'unexpected frontier outcome:' "$scratch/simulator.log" || {
    echo 'frontier scenario control failed before its outcome assertion' >&2; exit 1;
  }
  echo "FRONTIER-SCENARIO-CONTROL scenario=$1 changed outcome rejected"
}

# M1: the walk stops where the provider serves the id, not at an item of the terminal's frontier.
mutate Lockness/Frontier.lean 'fun id branch => decide ((id, branch) ∈ frontier)' 'fun id _ => (archive id).isSome'
witness 'example : walkToFrontier scheme currentArchive fuel selected (cache.map Prod.fst) starts = .ok providerStopWalk := by decide
example : idOf 5 ∈ fullWalk.visited ∧ idOf 5 ∉ knownIds cache providerStopWalk := by decide
example : ¬ FrontierWalkEquivalence walkToFrontier :=
  provider_stop_refutes_equivalence walkToFrontier (by decide)
#print axioms provider_stop_refutes_equivalence
#eval walkToFrontier scheme currentArchive fuel selected (cache.map Prod.fst) starts'
echo 'FRONTIER-MUTATION stop-read-from-provider: compiled production mutant stops at both starts the provider serves and knows nothing behind them; unchanged FrontierWalkEquivalence constructively false'
unchanged_proof_fails frontier_walk_equivalence
scenario_fails frontier-equals-mints

# M2: the body-hash check removed from the lineage link check the frontier walk shares.
mutate Lockness/Lineage.lean 'if scheme.txHash served.body = id then' 'if true then'
witness 'example : walkToMints scheme substitutedArchive fuel selected starts = .ok forgedFullWalk := by decide
example : walkToFrontier scheme substitutedArchive fuel selected (cache.map Prod.fst) starts = .ok forgedPartWalk := by decide
example : idOf 2 ∈ knownIds cache forgedPartWalk ∧ idOf 2 ∉ forgedFullWalk.visited := by decide
example : ¬ FrontierWalkEquivalence walkToFrontier :=
  unchecked_body_hash_refutes_equivalence walkToFrontier (by decide) (by decide)
#print axioms unchecked_body_hash_refutes_equivalence
#eval walkToMints scheme substitutedArchive fuel selected starts'
echo 'FRONTIER-MUTATION body-hash-check-removed: compiled production mutant accepts a forged mint under the merge id, so the cache built from the honest merge holds an id the walk to the mints never meets; unchanged FrontierWalkEquivalence constructively false'
unchanged_proof_fails frontier_walk_equivalence
scenario_fails frontier-equals-mints

# M3: reconciliation keeps every entry, reached or not.
mutate Lockness/Frontier.lean 'decide (entry.1 ∈ walk.reached)' 'true -- unreached entries kept'
witness 'example : reconcile cache partWalk = cache := by decide
example : idOf 7 ∈ cache.flatMap Prod.snd ∧ idOf 7 ∉ fullWalk.visited := unreached_state_is_outside_the_walk
example : ¬ ProbableReconciliation reconcile := keep_unreached_refutes_probable reconcile (by decide) (by decide)
#print axioms keep_unreached_refutes_probable
#eval reconcile cache partWalk'
echo 'FRONTIER-MUTATION unreached-entries-kept: compiled production mutant keeps the abandoned transfer of the rolled-back branch with its state, which holds an id outside the walk to the mints; unchanged ProbableReconciliation constructively false'
unchanged_proof_fails probable_reconciliation
scenario_fails probable-reached

# M4: the certain bound weakened from i + k < length to i < length.
mutate Lockness/Frontier.lean '∧ i + k < (tip chain).length' '∧ i < (tip chain).length -- certain bound weakened'
witness 'example : Certain 1 shortChain (p 1) := by decide
example : ¬ canonical (p 1) (rollback 1 [] shortChain) := by decide
example : ¬ CertainSurvivesRollback := weakened_bound_refutes_certain (by decide)
#print axioms weakened_bound_refutes_certain
#eval decide (canonical (p 1) (rollback 1 [] shortChain))'
echo 'FRONTIER-MUTATION certain-bound-weakened: compiled production mutant counts the newest point of a two-point branch as certain for k = 1 and a rollback of one point removes it; unchanged CertainSurvivesRollback constructively false'
unchanged_proof_fails certain_survives_rollback
scenario_fails certain-after-rollback
