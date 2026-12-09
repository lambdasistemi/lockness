#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
scratch=$(mktemp -d "$PWD/.lake/suffix-mutations.XXXXXX")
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
# Mutate the suffix source once, prove the edit applied, then recompile every dependent of the
# source so no stale unmutated model can be used. The repository's sources are never edited: the
# mutant lives in the scratch copy.
mutate() {
  local file=Lockness/Suffix.lean before=$1 after=$2
  [[ $(grep -oF "$before" "$file" | wc -l) = 1 ]] || {
    echo "mutation location not unique: $before" >&2; exit 1;
  }
  local source
  source=$(cat "$file")
  printf '%s\n' "${source/"$before"/"$after"}" > "$scratch/Suffix.lean"
  ! cmp -s "$file" "$scratch/Suffix.lean" || { echo 'mutation did not apply' >&2; exit 1; }
  [[ $(grep -oF "$after" "$scratch/Suffix.lean" | wc -l) = 1 ]] || {
    echo "mutation text not present once: $after" >&2; exit 1;
  }
  sha256sum "$file" "$scratch/Suffix.lean"
  # Start every mutant from the unmutated model, then compile the mutated source.
  cp .lake/build/lib/lean/Lockness/Suffix.olean "$scratch/Lockness/Suffix.olean"
  stage lean -o "$scratch/Lockness/Suffix.olean" "$scratch/Suffix.lean"
  stage lean -o "$scratch/Lockness/Counterexamples/SuffixFixtures.olean" Lockness/Counterexamples/SuffixFixtures.lean
  stage lean -o "$scratch/Lockness/Counterexamples/SuffixRefutation.olean" Lockness/Counterexamples/SuffixRefutation.lean
  stage lean -o "$scratch/Lockness/Sim/Suffix.olean" Lockness/Sim/Suffix.lean
}
# Back to the unmutated production, for the controls that run against it.
restore() {
  cp .lake/build/lib/lean/Lockness/Suffix.olean "$scratch/Lockness/Suffix.olean"
  cp .lake/build/lib/lean/Lockness/Counterexamples/SuffixFixtures.olean "$scratch/Lockness/Counterexamples/SuffixFixtures.olean"
  cp .lake/build/lib/lean/Lockness/Counterexamples/SuffixRefutation.olean "$scratch/Lockness/Counterexamples/SuffixRefutation.olean"
  cp .lake/build/lib/lean/Lockness/Sim/Suffix.olean "$scratch/Lockness/Sim/Suffix.olean"
}
write_witness() {
  printf 'import Lockness.Counterexamples.SuffixRefutation\nopen Lockness Lockness.Counterexamples Lockness.Counterexamples.AppExamples Lockness.Counterexamples.LedgerExamples Lockness.Counterexamples.VerdictExamples Lockness.Counterexamples.HistoryExamples Lockness.Counterexamples.SuffixExamples\n%s\n' "$1" > "$scratch/Witness.lean"
  sha256sum "$scratch/Witness.lean"
}
# The compiled witness executes against the mutant: acceptance by evaluation, then the
# constructive refutation of the unchanged guarantee.
witness() {
  write_witness "$1"
  stage lean "$scratch/Witness.lean"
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
# The unchanged proof must fail, with an error inside the named theorem's own lines.
unchanged_proof_fails() {
  local theorem=$1 first last line
  first=$(grep -n "^theorem $theorem " Lockness/SuffixProofs.lean | cut -d: -f1)
  [[ $(grep -c "^theorem $theorem " Lockness/SuffixProofs.lean) = 1 ]] || {
    echo "theorem not found once: $theorem" >&2; exit 1;
  }
  last=
  while read -r line; do
    if (( line > first )); then last=$((line - 1)); break; fi
  done < <(grep -nE '^(theorem|end) ' Lockness/SuffixProofs.lean | cut -d: -f1)
  [[ -n $last ]] || { echo "no end of theorem: $theorem" >&2; exit 1; }
  if stage lean Lockness/SuffixProofs.lean > "$scratch/failed-proof.log" 2>&1; then
    echo "unchanged suffix proof survived the mutation: $theorem" >&2; exit 1
  fi
  cat "$scratch/failed-proof.log"
  while read -r line; do
    if (( line >= first && line <= last )); then
      echo "UNCHANGED-PROOF-REJECTED theorem=$theorem lines=$first-$last error-line=$line"
      return 0
    fi
  done < <(grep -oE 'SuffixProofs\.lean:[0-9]+:[0-9]+: error' "$scratch/failed-proof.log" | cut -d: -f2)
  echo "no error inside $theorem (lines $first-$last); failure was elsewhere" >&2; exit 1
}
# The unchanged proof compiles against the unmutated production: the failure above is the mutant's.
unchanged_proof_holds() {
  restore
  stage lean Lockness/SuffixProofs.lean
  echo "UNCHANGED-PROOF-ACCEPTED on the unmutated production"
}
# The real scenario asserts its outcome, so the mutant must make it report an unexpected one.
scenario_fails() {
  if stage lean --run Main.lean history-suffix "$1" > "$scratch/simulator.log" 2>&1; then
    echo "suffix scenario accepted the mutant: $1" >&2; exit 1
  fi
  cat "$scratch/simulator.log"
  grep -qF 'unexpected suffix outcome:' "$scratch/simulator.log" || {
    echo 'suffix scenario control failed before its outcome assertion' >&2; exit 1;
  }
  echo "SUFFIX-SCENARIO-CONTROL scenario=$1 changed outcome rejected"
}
# The scenario passes on the unmutated production, so the failure above is the mutant's.
scenario_holds() {
  restore
  stage lean --run Main.lean history-suffix "$1" > "$scratch/simulator.log" 2>&1 || {
    cat "$scratch/simulator.log"; echo "scenario failed on the unmutated production: $1" >&2; exit 1;
  }
  echo "SUFFIX-SCENARIO-ACCEPTED scenario=$1 on the unmutated production"
}
# An unknown or missing scenario is a usage failure, never an accepted outcome.
usage_control() {
  local result=0
  stage lean --run Main.lean history-suffix "$@" > "$scratch/usage.log" 2>&1 || result=$?
  cat "$scratch/usage.log"
  [[ $result = 64 ]] || { echo "expected usage64, got $result" >&2; exit 1; }
  echo "SUFFIX-USAGE-CONTROL exit=$result args=$*"
}
usage_control unknown
usage_control

# M1: the root comparison removed from verifySuffix.
M1='example : acceptSuffix lastPolicy lastLinks publications selected verifiedProvider (suffixOffer otherSuffix) lastKeptShared = .ok (lastClaim otherBranch) := by decide
theorem m1_refutes : ¬ SuffixStateSoundness acceptSuffix :=
  wrong_root_refutes_state_soundness acceptSuffix (by decide)
#print axioms wrong_root_refutes_state_soundness'
unchanged_proof_holds
scenario_holds accepted
production_rejects "$M1"
mutate 'if policy.historyRoot state = appRoot then' 'if true then'
witness "$M1"
echo 'SUFFIX-MUTATION root-check-removed: compiled production mutant accepts a correctly started, linked suffix of the other branch whose rebuilt state is not the honest one; unchanged SuffixStateSoundness constructively false'
unchanged_proof_fails accept_suffix_state_sound
scenario_fails accepted

# M2: the link comparison removed from verifySuffix.
M2='example : acceptSuffix lastPolicy lastLinks publications selected verifiedProvider (suffixOffer skippingSuffix) lastKeptShared = .ok (lastClaim skippedBranch) := by decide
theorem m2_refutes : ¬ SuffixSequenceSoundness acceptSuffix :=
  skipped_item_refutes_sequence acceptSuffix (by decide)
#print axioms skipped_item_refutes_sequence'
scenario_holds unlinked
production_rejects "$M2"
mutate 'if linkedFrom links (some kept.id) suffix = true then' 'if true then'
witness "$M2"
echo 'SUFFIX-MUTATION link-check-removed: compiled production mutant accepts a suffix that skips an honest item and ends at the honest head, under every premise of the sequence guarantee; unchanged SuffixSequenceSoundness constructively false'
unchanged_proof_fails accept_suffix_sequence_sound
scenario_fails unlinked

# M3: the inclusion check removed from the reconciliation: the newest kept item is always chosen.
M3='example : reconcileKept onSelectedChain selected (honestRoot selected) [countKeptShared, countKeptOther] = (some countKeptOther, [countKeptShared, countKeptOther]) := by decide
example : acceptAfterRollback countPolicy countLinks onSelectedChain publications selected verifiedProvider (suffixOffer afterOtherSuffix) [countKeptShared, countKeptOther] = .ok (countClaim otherBranch) := by decide
theorem m3_refutes_reconciliation : ¬ CachedItemRollback reconcileKept :=
  keep_excluded_refutes_reconciliation reconcileKept (fun _ => rfl)
theorem m3_refutes_rollback : ¬ AfterRollbackUsesChosen reconcileKept acceptAfterRollback :=
  keep_excluded_refutes_rollback reconcileKept acceptAfterRollback (fun _ => rfl) (by decide)
theorem m3_refutes_chosen_on_chain : ¬ AfterRollbackChosenOnChain reconcileKept acceptAfterRollback :=
  keep_excluded_refutes_chosen_on_chain reconcileKept acceptAfterRollback (fun _ => rfl) (by decide)
#print axioms keep_excluded_refutes_rollback'
scenario_holds rollback-discard
scenario_holds keep-excluded
production_rejects "$M3"
mutate 'if inclusion root item.id = true then' 'if true then'
witness "$M3"
echo 'SUFFIX-MUTATION inclusion-check-removed: compiled production mutant chooses the newest kept item although it is not on the chain, folds the suffix after it and accepts the other branch'"'"'s history; unchanged CachedItemRollback and AfterRollbackUsesChosen constructively false'
unchanged_proof_fails reconcile_kept_cached_rollback
scenario_fails rollback-discard
scenario_fails keep-excluded

# M4: the start comparison removed from verifySuffix.
M4='example : verifySuffix lastPolicy lastLinks selected honestAppRoot lastKeptShared misstartedSuffix = .ok ⟨[sharedItem, selectedFirst, selectedSecond], [4]⟩ := by decide
theorem m4_refutes : ¬ SuffixRefusal verifySuffix :=
  misstarted_accepted_refutes_refusal verifySuffix ⟨[sharedItem, selectedFirst, selectedSecond], [4]⟩ (by decide)
#print axioms misstarted_accepted_refutes_refusal'
scenario_holds not-extending
production_rejects "$M4"
mutate 'if answer.start = kept.id then' 'if true then'
witness "$M4"
echo 'SUFFIX-MUTATION start-check-removed: compiled production mutant accepts a suffix that names another start, linked from the kept item and rebuilding the honest root; unchanged SuffixRefusal constructively false'
unchanged_proof_fails verify_suffix_refusal
scenario_fails not-extending
