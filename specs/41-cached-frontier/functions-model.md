# Functions

| Function | Arguments | Result |
| --- | --- | --- |
| walkGraph | scheme : LineageScheme; archive : Archive; fuel : Nat; selectedPoint : Chainpoint; stop : Bytes → Bool; starts : List OutRef | Except Refusal GraphWalk |
| walkToMints | scheme; archive; fuel; selectedPoint; starts | Except Refusal GraphWalk |
| walkToFrontier | scheme; archive; fuel; selectedPoint; frontier : List Bytes; starts | Except Refusal GraphWalk |
| reconcile | cache : List (Bytes × State); walk : GraphWalk | List (Bytes × State) |

The stop predicate of walkToFrontier is membership in the terminal's frontier. Every refusal carries the
selected point. FrontierWalkEquivalence quantifies two arbitrary archives (now and when the cache was
built) and concludes that the frontier walk's visited ids together with the cached ids behind each
reached item are exactly the walk to the mints' visited ids. CertainSurvivesRollback quantifies chains,
depths up to k and forks. ProbableReconciliation concludes that kept entries are reached and the
reconciled known set equals the walk to the mints. Exact statements are fixed in the slice contract.
