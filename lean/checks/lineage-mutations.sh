#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
scratch=$(mktemp -d "$PWD/.lake/lineage-mutations.XXXXXX")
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
# Mutate the actual production source once, prove the edit applied, then recompile every lineage
# dependent so no stale unmutated model can be used.
mutate() {
  local before=$1 after=$2
  [[ $(grep -oF "$before" Lockness/Lineage.lean | wc -l) = 1 ]] || {
    echo "mutation location not unique: $before" >&2; exit 1;
  }
  local source
  source=$(cat Lockness/Lineage.lean)
  printf '%s\n' "${source/"$before"/"$after"}" > "$scratch/Lineage.lean"
  ! cmp -s Lockness/Lineage.lean "$scratch/Lineage.lean" || { echo 'mutation did not apply' >&2; exit 1; }
  [[ $(grep -oF "$after" "$scratch/Lineage.lean" | wc -l) = 1 ]] || {
    echo "mutation text not present once: $after" >&2; exit 1;
  }
  sha256sum Lockness/Lineage.lean "$scratch/Lineage.lean"
  stage lean -o "$scratch/Lockness/Lineage.olean" "$scratch/Lineage.lean"
  stage lean -o "$scratch/Lockness/Counterexamples/LineageFixtures.olean" Lockness/Counterexamples/LineageFixtures.lean
  stage lean -o "$scratch/Lockness/Counterexamples/LineageRefutation.olean" Lockness/Counterexamples/LineageRefutation.lean
  stage lean -o "$scratch/Lockness/Sim/Lineage.olean" Lockness/Sim/Lineage.lean
}
# The compiled witness executes against the mutant: acceptance by evaluation, then the
# constructive refutation of the unchanged guarantee.
witness() {
  printf 'import Lockness.Counterexamples.LineageRefutation\nopen Lockness Lockness.Counterexamples Lockness.Counterexamples.AppExamples Lockness.Counterexamples.LineageExamples\n%s\n' "$1" > "$scratch/Witness.lean"
  sha256sum "$scratch/Witness.lean"
  stage lean "$scratch/Witness.lean"
}
# The unchanged proof must fail, with an error inside the named theorem's own lines.
unchanged_proof_fails() {
  local theorem=$1 first last line
  first=$(grep -n "^theorem $theorem " Lockness/LineageProofs.lean | cut -d: -f1)
  [[ $(grep -c "^theorem $theorem " Lockness/LineageProofs.lean) = 1 ]] || {
    echo "theorem not found once: $theorem" >&2; exit 1;
  }
  last=
  while read -r line; do
    if (( line > first )); then last=$((line - 1)); break; fi
  done < <(grep -nE '^(theorem|end) ' Lockness/LineageProofs.lean | cut -d: -f1)
  [[ -n $last ]] || { echo "no end of theorem: $theorem" >&2; exit 1; }
  if stage lean Lockness/LineageProofs.lean > "$scratch/failed-proof.log" 2>&1; then
    echo "unchanged lineage proof survived the mutation: $theorem" >&2; exit 1
  fi
  cat "$scratch/failed-proof.log"
  while read -r line; do
    if (( line >= first && line <= last )); then
      echo "UNCHANGED-PROOF-REJECTED theorem=$theorem lines=$first-$last error-line=$line"
      return 0
    fi
  done < <(grep -oE 'LineageProofs\.lean:[0-9]+:[0-9]+: error' "$scratch/failed-proof.log" | cut -d: -f2)
  echo "no error inside $theorem (lines $first-$last); failure was elsewhere" >&2; exit 1
}
# The unchanged proof still verifies: the mutant is a named survivor, never a failure to hide.
unchanged_proof_survives() {
  stage lean Lockness/LineageProofs.lean > "$scratch/surviving-proof.log" 2>&1 || {
    cat "$scratch/surviving-proof.log"
    echo "unchanged lineage proof rejected a mutant recorded as a survivor: $1" >&2; exit 1
  }
  echo "UNCHANGED-PROOF-VERIFIES theorem=$1"
}
# The real scenario asserts its outcome, so the mutant must make it report an unexpected one.
scenario_fails() {
  if stage lean --run Main.lean lineage "$1" > "$scratch/simulator.log" 2>&1; then
    echo "lineage scenario accepted the mutant: $1" >&2; exit 1
  fi
  cat "$scratch/simulator.log"
  grep -qF 'unexpected lineage outcome:' "$scratch/simulator.log" || {
    echo 'lineage scenario control failed before its outcome assertion' >&2; exit 1;
  }
  echo "LINEAGE-SCENARIO-CONTROL scenario=$1 changed outcome rejected"
}

# M1: the served body is accepted under any id, whatever it hashes to.
mutate 'if scheme.txHash served.body = id then' 'if true then'
witness 'example : walkLineage scheme substitutedArchive 5 selected start = .ok [idOf 6, idOf 10, idOf 4] := by decide
example : idOf 1 ∉ [idOf 6, idOf 10, idOf 4] := by decide
example : ¬ LineageCompleteness walkLineage :=
  unchecked_body_hash_refutes_completeness walkLineage (by decide)
#print axioms unchecked_body_hash_refutes_completeness
#eval walkLineage scheme substitutedArchive 5 selected start'
echo 'LINEAGE-MUTATION body-hash-check-removed: compiled production mutant accepts a forged mint under the second transfer id; unchanged LineageCompleteness constructively false'
unchanged_proof_fails walk_lineage_complete
scenario_fails substituted-body

# M2: the walk stops where the provider says the history is complete, not at the mint.
mutate 'if branch = true ∧ body.mintsToken = true then .ok [start.txId]' 'if (branch = true ∧ body.mintsToken = true) ∨ start.txId = [170, 2] then .ok [start.txId]'
witness 'example : walkLineage scheme honestArchive 5 selected start = .ok [idOf 6, idOf 10, idOf 4, claimedId] := by decide
example : idOf 1 ∉ [idOf 6, idOf 10, idOf 4, claimedId] := by decide
example : ¬ LineageCompleteness walkLineage :=
  stop_on_claim_refutes_completeness walkLineage (by decide)
#print axioms stop_on_claim_refutes_completeness
#eval walkLineage scheme honestArchive 5 selected start'
echo 'LINEAGE-MUTATION stop-on-claim: compiled production mutant stops at a provider-chosen id and misses the mint; unchanged LineageCompleteness constructively false'
unchanged_proof_fails walk_lineage_complete
scenario_fails stop-on-claim

# M3: the followed output is not required to carry the token.
mutate 'if scheme.carries output = true then some (flag, body) else none' 'some (flag, body) -- carrying check removed'
witness 'example : walkLineage scheme withheldArchive 5 selected start = .ok [idOf 6, idOf 10, idOf 4, idOf 3, idOf 1] := by decide
example : idOf 3 ∈ [idOf 6, idOf 10, idOf 4, idOf 3, idOf 1] := by decide
example : ¬ LineageCompleteness walkLineage :=
  unchecked_carrying_refutes_completeness walkLineage (by decide)
#print axioms unchecked_carrying_refutes_completeness
#eval walkLineage scheme withheldArchive 5 selected start'
echo 'LINEAGE-MUTATION carrying-check-removed: compiled production mutant follows an irrelevant transaction into the result; unchanged LineageCompleteness constructively false'
unchanged_proof_fails walk_lineage_complete
scenario_fails two-carrying-inputs

# M4: an exhausted fuel accepts the prefix gathered so far.
mutate '| 0 => .error (.evidenceFailure selectedPoint)' '| 0 => .ok [start.txId]'
witness 'example : walkLineage scheme honestArchive 3 selected start = .ok [idOf 6, idOf 10, idOf 4, idOf 2] := by decide
example : idOf 1 ∉ [idOf 6, idOf 10, idOf 4, idOf 2] := by decide
example : ¬ LineageCompleteness walkLineage :=
  partial_fuel_refutes_completeness walkLineage (by decide)
#print axioms partial_fuel_refutes_completeness
#eval walkLineage scheme honestArchive 3 selected start'
echo 'LINEAGE-MUTATION partial-fuel-accepted: compiled production mutant accepts a prefix when fuel is exhausted; unchanged LineageCompleteness constructively false'
unchanged_proof_fails walk_lineage_complete
scenario_fails exhausted-fuel

# M5 (branch from the served flag): the served flag is not checked against the branch the index
# selects, so a provider's flag alone sends the walk through the wrong inputs of an honest body
# and a forged predecessor is accepted.
mutate 'if flag = ordinary then' 'if true then'
witness 'example : walkLineage scheme invalidFlagArchive 5 selected start = .ok [idOf 6, idOf 10, idOf 4, idOf 9] := by decide
example : idOf 1 ∉ [idOf 6, idOf 10, idOf 4, idOf 9] := by decide
example : ¬ LineageCompleteness walkLineage :=
  served_flag_branch_refutes_completeness walkLineage (by decide)
#print axioms served_flag_branch_refutes_completeness
#eval walkLineage scheme invalidFlagArchive 5 selected start'
echo 'LINEAGE-MUTATION flag-agreement-removed: compiled production mutant lets the served flag pick the inputs and accepts a forged predecessor; unchanged LineageCompleteness constructively false'
unchanged_proof_fails walk_lineage_complete
scenario_fails flag-disagrees

# M6 (index branch ignored): the inputs followed are always the ordinary ones, so a collateral
# return is walked through the ordinary inputs of its invalid transaction.
mutate 'match (body.effectiveInputs branch).filter' 'match body.inputs.filter'
witness 'example : walkLineage scheme forgedAvailableArchive 5 selected start = .ok [idOf 6, idOf 10, idOf 9] := by decide
example : idOf 1 ∉ [idOf 6, idOf 10, idOf 9] := by decide
example : ¬ LineageCompleteness walkLineage :=
  ordinary_inputs_refute_completeness walkLineage (by decide)
#print axioms ordinary_inputs_refute_completeness
#eval walkLineage scheme forgedAvailableArchive 5 selected start'
echo 'LINEAGE-MUTATION branch-ignored: compiled production mutant follows the ordinary inputs of a collateral return into a forged mint; unchanged LineageCompleteness constructively false'
unchanged_proof_fails walk_lineage_complete
scenario_fails collateral-return

# Named survivor. The edit does not break the unchanged proof, and it is recorded with its reason.
# Several carrying inputs are not refused but the first is followed. Under OneCarrier a served
# carrying input is the one honest carrying input, so no premise-satisfying chain has two.
mutate '| [input] =>' '| input :: _ =>'
witness 'example : walkLineage scheme extendedArchive 5 selected twoCarryingStart ≠ .error (.evidenceFailure selected) := by decide
#eval walkLineage scheme extendedArchive 5 selected twoCarryingStart'
unchanged_proof_survives walk_lineage_complete
scenario_fails two-carrying-inputs
echo 'LINEAGE-SURVIVOR several-carrying-inputs-refusal-removed: unchanged LineageCompleteness still verifies; the premises leave no chain with two carrying inputs, so the refusal guards a state the guarantee never reaches and the two-carrying-inputs journey is the only observer of the check. The flag-agreement check is not a survivor: the walk follows the inputs of the served flag, so the proof needs it'
