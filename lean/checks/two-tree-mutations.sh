#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
scratch=$(mktemp -d "$PWD/.lake/two-tree-mutations.XXXXXX")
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
# Mutate the actual production source once, prove the edit applied, then recompile every two-tree
# dependent so no stale unmutated model can be used.
mutate() {
  local before=$1 after=$2
  [[ $(grep -oF "$before" Lockness/TwoTree.lean | wc -l) = 1 ]] || {
    echo "mutation location not unique: $before" >&2; exit 1;
  }
  local source
  source=$(cat Lockness/TwoTree.lean)
  printf '%s\n' "${source/"$before"/"$after"}" > "$scratch/TwoTree.lean"
  ! cmp -s Lockness/TwoTree.lean "$scratch/TwoTree.lean" || { echo 'mutation did not apply' >&2; exit 1; }
  [[ $(grep -oF "$after" "$scratch/TwoTree.lean" | wc -l) = 1 ]] || {
    echo "mutation text not present once: $after" >&2; exit 1;
  }
  sha256sum Lockness/TwoTree.lean "$scratch/TwoTree.lean"
  stage lean -o "$scratch/Lockness/TwoTree.olean" "$scratch/TwoTree.lean"
  stage lean -o "$scratch/Lockness/Counterexamples/TwoTreeFixtures.olean" Lockness/Counterexamples/TwoTreeFixtures.lean
  stage lean -o "$scratch/Lockness/Counterexamples/TwoTreeRefutation.olean" Lockness/Counterexamples/TwoTreeRefutation.lean
  stage lean -o "$scratch/Lockness/Sim/TwoTree.olean" Lockness/Sim/TwoTree.lean
}
# The compiled witness executes against the mutant: acceptance of a forgery by evaluation, then the
# constructive refutation of the unchanged guarantee.
witness() {
  printf 'import Lockness.Counterexamples.TwoTreeRefutation\nopen Lockness Lockness.Counterexamples Lockness.Counterexamples.AppExamples Lockness.Counterexamples.LedgerExamples Lockness.Counterexamples.CompletenessExamples Lockness.Counterexamples.TwoTreeExamples\n%s\n' "$1" > "$scratch/Witness.lean"
  sha256sum "$scratch/Witness.lean"
  stage lean "$scratch/Witness.lean"
}
# The unchanged proof must fail, with an error inside the named theorem's own lines.
unchanged_proof_fails() {
  local theorem=$1 first last line
  first=$(grep -n "^theorem $theorem " Lockness/TwoTreeProofs.lean | cut -d: -f1)
  [[ $(grep -c "^theorem $theorem " Lockness/TwoTreeProofs.lean) = 1 ]] || {
    echo "theorem not found once: $theorem" >&2; exit 1;
  }
  last=
  while read -r line; do
    if (( line > first )); then last=$((line - 1)); break; fi
  done < <(grep -nE '^(theorem|end) ' Lockness/TwoTreeProofs.lean | cut -d: -f1)
  [[ -n $last ]] || { echo "no end of theorem: $theorem" >&2; exit 1; }
  if stage lean Lockness/TwoTreeProofs.lean > "$scratch/failed-proof.log" 2>&1; then
    echo "unchanged two-tree proof survived the mutation: $theorem" >&2; exit 1
  fi
  cat "$scratch/failed-proof.log"
  while read -r line; do
    if (( line >= first && line <= last )); then
      echo "UNCHANGED-PROOF-REJECTED theorem=$theorem lines=$first-$last error-line=$line"
      return 0
    fi
  done < <(grep -oE 'TwoTreeProofs\.lean:[0-9]+:[0-9]+: error' "$scratch/failed-proof.log" | cut -d: -f2)
  echo "no error inside $theorem (lines $first-$last); failure was elsewhere" >&2; exit 1
}
# The real scenario asserts its outcome, so the mutant must make it report an unexpected one.
scenario_fails() {
  if stage lean --run Main.lean two-tree "$1" > "$scratch/simulator.log" 2>&1; then
    echo "two-tree scenario accepted the mutant: $1" >&2; exit 1
  fi
  cat "$scratch/simulator.log"
  grep -qF 'unexpected two-tree outcome:' "$scratch/simulator.log" || {
    echo 'two-tree scenario control failed before its outcome assertion' >&2; exit 1;
  }
  echo "TWO-TREE-SCENARIO-CONTROL scenario=$1 changed outcome rejected"
}

# M1: the combination of the two answered tree roots is never compared with the accepted root.
mutate 'if scheme.combine answer.addressRoot answer.assetRoot = acceptedRoot then' 'if true then'
witness 'example : acceptMember treePolicy honestScheme publications selected .asset forgedKey substitutedAnswer =
    .ok forgedClaim := by decide
example : forgedClaim.entry ∉ storedLedger selected := by decide
example : honestCombine substitutedAnswer.addressRoot substitutedAnswer.assetRoot ≠ acceptedRoot := by decide
example : ¬ MemberSoundness acceptMember :=
  substituted_tree_root_refutes_soundness acceptMember (by decide)
#print axioms substituted_tree_root_refutes_soundness
#eval acceptMember treePolicy honestScheme publications selected .asset forgedKey substitutedAnswer'
echo 'TWO-TREE-MUTATION combination-check-removed: compiled production mutant accepts the forged asset root; unchanged MemberSoundness constructively false'
unchanged_proof_fails accept_member_sound
scenario_fails substituted-tree-root

# M2: the leaf is checked against the served output bytes, not their hash.
mutate 'key (scheme.outputHash answer.output) = true' 'key answer.output = true'
witness 'example : acceptMember treePolicy honestScheme publications selected .address unhashedKey unhashedAnswer =
    .ok unhashedClaim := by decide
example : unhashedClaim.entry ∉ storedLedger selected := by decide
example : ¬ MemberSoundness acceptMember :=
  unhashed_leaf_refutes_soundness acceptMember (by decide)
#print axioms unhashed_leaf_refutes_soundness
#eval acceptMember treePolicy honestScheme publications selected .address unhashedKey unhashedAnswer'
echo 'TWO-TREE-MUTATION unhashed-leaf: compiled production mutant accepts an output whose bytes are a leaf hash; unchanged MemberSoundness constructively false'
unchanged_proof_fails accept_member_sound
scenario_fails unhashed-leaf

# M3: the root of the requested tree is always the address root.
mutate '| .asset => answer.assetRoot' '| .asset => answer.addressRoot'
witness 'example : acceptMember treePolicy honestScheme publications selected .asset swappedKey (honestAnswer entry₃) =
    .ok swappedClaim := by decide
example : swappedKey ∉ keysAt .asset entry₃ := by decide
example : ¬ MemberSoundness acceptMember :=
  wrong_tree_root_refutes_soundness acceptMember (by decide)
#print axioms wrong_tree_root_refutes_soundness
#eval acceptMember treePolicy honestScheme publications selected .asset swappedKey (honestAnswer entry₃)'
echo 'TWO-TREE-MUTATION wrong-tree-root: compiled production mutant accepts an address leaf as an asset member; unchanged MemberSoundness constructively false'
unchanged_proof_fails accept_member_sound
scenario_fails asset-member
