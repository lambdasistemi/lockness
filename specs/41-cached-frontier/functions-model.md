# Functions

| Function | Arguments | Result |
| --- | --- | --- |
| walkGraph | scheme : LineageScheme; archive : Archive; fuel : Nat; selectedPoint : Chainpoint; stop : Bytes → Bool; starts : List OutRef | Except Refusal GraphWalk |
| walkToMints | scheme; archive; fuel; selectedPoint; starts | Except Refusal GraphWalk |
| walkToFrontier | scheme; archive; fuel; selectedPoint; frontier : List Bytes; starts | Except Refusal GraphWalk |
| reconcile | cache : List (Bytes × State); walk : GraphWalk | List (Bytes × State) |
| verifySuffix | policy : Policy; links : HashChainLinks; selectedPoint : Chainpoint; appRoot : Root; kept : KeptItem; answer : SuffixAnswer | Except Refusal HistoryResult |
| acceptSuffix | policy; links; publications : List Publication; selectedPoint; provider : Provider; suffixes : Chainpoint → Option SuffixAnswer; kept | Except Refusal HistoryClaim |
| reconcileKept | inclusion : InclusionCheck; selectedPoint; root : Root; kept : List KeptItem (oldest first) | Option KeptItem × List KeptItem |
| endorsers | policy : Policy; windows : List AnchorWindow; point : Chainpoint | List Key |
| chainView | policy; windows | List Chainpoint |
| selectPoint | policy; windows | Option Chainpoint |

verifySuffix refuses at the selected point a suffix whose start is not the kept item's id or whose
relevant items are not linked from it; otherwise it folds the relevant suffix from the kept state and
checks the root. acceptSuffix keeps acceptHistory's order (root in context, acquisition, ledger check)
and takes the suffix for the selected point. reconcileKept returns the newest kept item whose inclusion
check passes and the kept list cut after it.

The stop predicate of walkToFrontier is membership in the terminal's frontier. Every refusal carries the
selected point. FrontierWalkEquivalence quantifies two arbitrary archives (now and when the cache was
built) and concludes that the frontier walk's visited ids together with the cached ids behind each
reached item are exactly the walk to the mints' visited ids. CertainSurvivesRollback quantifies chains,
depths up to k and forks. ProbableReconciliation concludes that kept entries are reached and the
reconciled known set equals the walk to the mints. Exact statements are fixed in the slice contract.
