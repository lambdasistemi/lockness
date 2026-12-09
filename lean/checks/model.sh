#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
stage() {
  printf 'STAGE command='; printf '%q ' "$@"; printf '\n'
  local result=0
  "$@" || result=$?
  printf 'STAGE exit=%s\n' "$result"
  return "$result"
}
stage lean --version
mapfile -t modules < <(find Lockness -type f -name '*.lean' | sort)
(( ${#modules[@]} > 0 )) || { echo 'empty model source inventory'; exit 1; }
# This lexical rule enforces source policy; the axiom audit checks stored proofs.
if grep -Enw 'sorry|admit' "${modules[@]}" Lockness.lean Main.lean; then
  echo 'source hole policy rejected the model' >&2; exit 1
fi
stage lake build
scratch=$(mktemp -d "$PWD/.lake/model-gate.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
# Import every module, including orphans, before inspecting elaborated declarations.
for file in "${modules[@]}"; do
  module=${file%.lean}; module=${module//\//.}
  printf 'import %s\n' "$module"
done > "$scratch/Inventory.lean"
printf '\n#audit_lockness\n#inventory_lockness_declarations\n' >> "$scratch/Inventory.lean"
stage lake env lean "$scratch/Inventory.lean"
for hole in sorry admit axiom anonymous; do
  if [[ $hole = axiom ]]; then
    declaration='axiom escape : False'
    diagnostic='custom model axiom'
  elif [[ $hole = anonymous ]]; then
    declaration='example : True := by sorry'
    diagnostic='declaration uses `sorry`'
  else
    declaration="theorem escape : True := by $hole"
    diagnostic='unapproved axiom sorryAx'
  fi
  printf 'import Lockness.Axioms\nnamespace Lockness.HoleControl\n%s\nend Lockness.HoleControl\n#audit_lockness\n' "$declaration" > "$scratch/Hole.lean"
  flags=()
  [[ $hole != anonymous ]] || flags=(-DwarningAsError=true)
  if stage lake env lean "${flags[@]}" "$scratch/Hole.lean" > "$scratch/hole.log" 2>&1; then
    echo "hole policy accepted $hole" >&2; exit 1
  fi
  cat "$scratch/hole.log"
  grep -qF "$diagnostic" "$scratch/hole.log" || { echo 'hole control failed for setup instead of policy'; exit 1; }
  echo "HOLE-POLICY rejected=$hole"
done
stage lake exe lockness-sim accept-root honest
stage lake exe lockness-sim accept-root untrusted-key
stage lake exe lockness-sim accept-root subset-mutation
stage lake env lean Lockness/Counterexamples/SubsetMutation.lean
stage lake env bash checks/mutations.sh
stage lake env lean Lockness/Tests/Session.lean
stage lake env lean Lockness/Counterexamples/SessionMutation.lean
stage lake exe lockness-sim session honest
stage lake exe lockness-sim session absent-point
stage lake exe lockness-sim session newer-point
stage lake env bash checks/session-mutations.sh
usage_failure() {
  local diagnostic=$1 result=0
  shift
  stage lake exe lockness-sim "$@" > "$scratch/usage.log" 2>&1 || result=$?
  cat "$scratch/usage.log"
  [[ $result = 64 ]] || { echo "expected usage64, got $result" >&2; exit 1; }
  grep -qF "$diagnostic" "$scratch/usage.log"
  echo "USAGE-CONTROL exit=$result args=$*"
}
stage lake env lean Lockness/Tests/Ledger.lean
stage lake env lean Lockness/Counterexamples/LedgerRootMutation.lean
stage lake env lean Lockness/Counterexamples/LedgerUniqueness.lean
stage lake exe lockness-sim ledger honest
stage lake exe lockness-sim ledger substituted-root
stage lake exe lockness-sim ledger duplicate-asset
stage lake env bash checks/ledger-mutations.sh
usage_failure 'unknown ledger scenario' ledger unknown
usage_failure 'usage: lockness-sim' ledger
usage_failure 'unknown session scenario'  session unknown
usage_failure 'usage: lockness-sim' unknown
usage_failure 'usage: lockness-sim' session
usage_failure 'unknown accept-root scenario' accept-root unknown
# An unknown scenario must be a usage failure, never an accepted root outcome.
if stage lake exe lockness-sim accept-root unknown > "$scratch/scenario.log" 2>&1; then
  echo 'unknown scenario accepted' >&2; exit 1
fi
cat "$scratch/scenario.log"
grep -qF 'unknown accept-root scenario' "$scratch/scenario.log"
stage lake env lean Lockness/Tests/App.lean
stage lake env lean Lockness/Counterexamples/AppRootMutation.lean
stage lake env lean Lockness/Counterexamples/AppAmbiguity.lean
stage lake exe lockness-sim app honest
stage lake exe lockness-sim app replaced-root
stage lake exe lockness-sim app nested
stage lake exe lockness-sim app ambiguous-value
stage lake env bash checks/app-mutations.sh
usage_failure 'unknown app scenario' app unknown
usage_failure 'app <honest|replaced-root|nested|ambiguous-value>' app
stage lake env lean Lockness/Tests/Verdict.lean
stage lake env lean Lockness/Counterexamples/VerdictPromotion.lean
stage lake exe lockness-sim verdict verified
stage lake exe lockness-sim verdict no-witness
stage lake exe lockness-sim verdict unbound-session
stage lake exe lockness-sim verdict no-verifier
stage lake exe lockness-sim verdict wrong-witness
stage lake exe lockness-sim verdict misbound
stage lake exe lockness-sim verdict promoted
stage lake env bash checks/verdict-mutations.sh
usage_failure 'unknown verdict scenario' verdict unknown
usage_failure 'verdict <verified|no-witness|unbound-session|no-verifier|wrong-witness|misbound|promoted>' verdict
stage lake env lean Lockness/Tests/Context.lean
stage lake env lean Lockness/Counterexamples/ContextRefutation.lean
stage lake exe lockness-sim context honest
stage lake exe lockness-sim context wrong-network-point
stage lake exe lockness-sim context wrong-network-publication
stage lake exe lockness-sim context unaccepted-scheme
stage lake exe lockness-sim context unbound-message
stage lake env bash checks/context-mutations.sh
usage_failure 'unknown context scenario' context unknown
usage_failure 'context <honest|wrong-network-point|wrong-network-publication|unaccepted-scheme|unbound-message>' context
stage lake env lean Lockness/Tests/Act.lean
stage lake env lean Lockness/Counterexamples/SettlementRollback.lean
stage lake exe lockness-sim effect construct
stage lake exe lockness-sim effect settled-effect
stage lake exe lockness-sim effect rolled-back
stage lake exe lockness-sim effect unverified-construct
stage lake exe lockness-sim effect unverified-effect
stage lake env bash checks/effect-mutations.sh
usage_failure 'unknown effect scenario' effect unknown
usage_failure 'effect <construct|settled-effect|rolled-back|unverified-construct|unverified-effect>' effect
stage lake env lean Lockness/Tests/Completeness.lean
stage lake env lean Lockness/Counterexamples/CompletenessRefutation.lean
stage lake exe lockness-sim completeness address-prefix
stage lake exe lockness-sim completeness asset-unique
stage lake exe lockness-sim completeness omitted-entry
stage lake exe lockness-sim completeness extra-entry
stage lake exe lockness-sim completeness empty-prefix
stage lake exe lockness-sim completeness unsound-proof
stage lake env bash checks/completeness-mutations.sh
usage_failure 'unknown completeness scenario' completeness unknown
usage_failure 'completeness <address-prefix|asset-unique|omitted-entry|extra-entry|empty-prefix|unsound-proof>' completeness
stage lake env lean Lockness/Tests/History.lean
stage lake env lean Lockness/Counterexamples/HistoryRefutation.lean
stage lake exe lockness-sim history accepted
stage lake exe lockness-sim history forged-transaction
stage lake exe lockness-sim history missing-relevant
stage lake exe lockness-sim history irrelevant-extras
stage lake exe lockness-sim history root-comparison-removed
stage lake exe lockness-sim history context-dependent-relevance
stage lake exe lockness-sim history cancelling-pair
stage lake env bash checks/history-mutations.sh
usage_failure 'unknown history scenario' history unknown
usage_failure 'history <accepted|forged-transaction|missing-relevant|irrelevant-extras|root-comparison-removed|context-dependent-relevance|cancelling-pair>' history
echo "HISTORY-GATE passed journeys=7 state=primary-under-state-root-collision-resistance sequence=conditional-on-history-commitment-injectivity mutations=root-comparison-removed,context-dependent-relevance,state-root-projection"
stage lake env lean Lockness/Tests/TwoTree.lean
stage lake env lean Lockness/Counterexamples/TwoTreeRefutation.lean
stage lake exe lockness-sim two-tree address-member
stage lake exe lockness-sim two-tree asset-member
stage lake exe lockness-sim two-tree substituted-tree-root
stage lake exe lockness-sim two-tree wrong-point
stage lake exe lockness-sim two-tree one-tree-root
stage lake exe lockness-sim two-tree unhashed-leaf
stage lake env bash checks/two-tree-mutations.sh
usage_failure 'unknown two-tree scenario' two-tree unknown
usage_failure 'two-tree <address-member|asset-member|substituted-tree-root|wrong-point|one-tree-root|unhashed-leaf>' two-tree
echo "TWO-TREE-GATE passed journeys=6 membership=both-trees-over-combined-root leaf=hashed-output combination=binds-both-roots mutations=combination-check-removed,unhashed-leaf,wrong-tree-root"
stage lake env lean Lockness/Tests/Lineage.lean
stage lake exe lockness-sim lineage complete
stage lake exe lockness-sim lineage invalid-flag
stage lake exe lockness-sim lineage two-carrying-inputs
stage lake exe lockness-sim lineage exhausted-fuel
stage lake env lean Lockness/Counterexamples/LineageRefutation.lean
stage lake exe lockness-sim lineage substituted-body
stage lake exe lockness-sim lineage stop-on-claim
stage lake exe lockness-sim lineage collateral-return
stage lake exe lockness-sim lineage flag-disagrees
stage lake exe lockness-sim lineage index-out-of-range
usage_failure 'unknown lineage scenario' lineage unknown
usage_failure 'lineage <complete|substituted-body|stop-on-claim|invalid-flag|two-carrying-inputs|exhausted-fuel|collateral-return|flag-disagrees|index-out-of-range>' lineage
stage lake env bash checks/lineage-mutations.sh
echo "LINEAGE-GATE passed journeys=9 completeness=accepted-walk-from-live-output-lists-exactly-the-transactions-whose-effective-outputs-carry-the-token-valid-or-collateral-return-ending-at-the-mint ids=no-duplicates links=body-hash-flag-agreement-carrying-and-fuel branch=index-selects-ordinary-or-collateral-return mutations=body-hash-check-removed,stop-on-claim,carrying-check-removed,partial-fuel-accepted,flag-agreement-removed,branch-ignored survivors=several-carrying-inputs-refusal-removed"
stage lake env lean Lockness/Tests/Frontier.lean
stage lake env lean Lockness/Counterexamples/FrontierRefutation.lean
stage lake exe lockness-sim frontier frontier-equals-mints
stage lake exe lockness-sim frontier stop-on-claim
stage lake exe lockness-sim frontier certain-after-rollback
stage lake exe lockness-sim frontier probable-reached
stage lake exe lockness-sim frontier probable-unreached
stage lake exe lockness-sim frontier keep-unreached
usage_failure 'unknown frontier scenario' frontier unknown
usage_failure 'frontier <frontier-equals-mints|stop-on-claim|certain-after-rollback|probable-reached|probable-unreached|keep-unreached>' frontier
stage lake env bash checks/frontier-mutations.sh
echo "FRONTIER-GATE passed journeys=6 equivalence=frontier-walk-plus-cached-ids-behind-reached-items-equals-walk-to-mints-under-body-hash-binding-only items=id-with-branch stop=terminal-frontier-never-provider-claim certain=point-deeper-than-k-survives-rollback-of-at-most-k probable=reconcile-keeps-only-reached-entries mutations=stop-read-from-provider,body-hash-check-removed,unreached-entries-kept,certain-bound-weakened"
stage lake env lean Lockness/Tests/Suffix.lean
stage lake env lean Lockness/Counterexamples/SuffixRefutation.lean
stage lake exe lockness-sim history-suffix accepted
stage lake exe lockness-sim history-suffix not-extending
stage lake exe lockness-sim history-suffix other-branch
stage lake exe lockness-sim history-suffix unlinked
stage lake exe lockness-sim history-suffix rollback-discard
stage lake exe lockness-sim history-suffix keep-excluded
usage_failure 'unknown history-suffix scenario' history-suffix unknown
usage_failure 'history-suffix <accepted|not-extending|other-branch|unlinked|rollback-discard|keep-excluded>' history-suffix
stage lake env bash checks/suffix-mutations.sh
echo "SUFFIX-GATE passed journeys=6 state=accepted-suffix-from-reached-kept-state-rebuilds-honest-state sequence=kept-history-followed-by-accepted-suffix-is-honest-under-hash-chain-and-head-commitment refusal=start-and-link rollback=newest-confirmed-kept-item-chosen-and-fold-from-its-state-only mutations=root-check-removed,link-check-removed,inclusion-check-removed,start-check-removed"
stage lake env lean Lockness/Tests/Windows.lean
stage lake env lean Lockness/Counterexamples/WindowsRefutation.lean
stage lake exe lockness-sim anchors agreeing
stage lake exe lockness-sim anchors lagging-anchor
stage lake exe lockness-sim anchors single-publisher-quorum
stage lake exe lockness-sim anchors disjoint-windows
stage lake exe lockness-sim anchors untrusted-window
stage lake exe lockness-sim anchors tie
usage_failure 'unknown anchors scenario' anchors unknown
usage_failure 'anchors <agreeing|lagging-anchor|single-publisher-quorum|disjoint-windows|untrusted-window|tie>' anchors
stage lake env bash checks/windows-mutations.sh
echo "WINDOWS-GATE passed journeys=6 view=points-every-key-of-an-accepted-set-of-trusted-keys-publishes selection=newest-common-point-tie-refused quorum=single-publisher-excluded limit=freshness-of-the-slowest-anchor-of-the-accepted-set mutations=trusted-filter-removed,candidate-check-replaced,first-point-selected,agreed-point-dropped,always-refusing-selector,deduplication-removed"
echo "MODEL-GATE passed sources=${#modules[@]} proofs=kernel-checked scenarios=root-session-ledger-app-verdict-context-effect-completeness completeness=accepted-root-and-requested-prefix-only lineage=walk-complete-from-live-output-to-mint frontier=cached-walk-equals-walk-to-mints verdict=no-promotion context=network-and-scheme-refused effect=verified-bound-and-settled-only settlement=conditional-on-continued-ancestry-and-consensus messages=abstract-binding lifecycle=repeated-expiry-release-abandon signatures=abstract app-proofs=abstract completeness-proofs=abstract deployment=unestablished"
