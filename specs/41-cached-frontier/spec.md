# A cached frontier for any query graph, and the light client's caches

Issue: [#41](https://github.com/lambdasistemi/lockness/issues/41), parent #16, milestone V1.
Design source: #41 "General form: a cached frontier for any query graph" and its two acceptance
additions; #43 "What a light client costs". Builds on the lineage walk of #45.

## User stories

As a terminal that reads history, I keep a frontier of verified transaction ids and, on each query,
walk back from outputs proven live at my selected point only until I reach a frontier item or a mint;
what I then know is exactly what a walk all the way to the mints would give me.

As the same terminal, I keep items deeper than the security parameter as a certain cache that no
rollback within that bound invalidates, and items inside the rollback window as a probable cache I use
only when my current walk reaches them; state derived from an item my walk did not reach is dropped.

As a design reviewer, I run `lake exe lockness-sim frontier <scenario>` to see each statement and its
counterexamples.

| Requirement | Observable success |
| --- | --- |
| frontier-equivalence | Under body-hash collision resistance only: the ids walked to the frontier, together with the cached ids behind each frontier item the walk reached, are exactly the ids of the walk to the mints, whichever provider served the cache. |
| frontier-counterexample | A walk that stops on a provider's statement instead of a reached frontier item accepts a result that hides a relevant transaction. Compiled witness and constructive refutation. |
| certain-cache | A point more than the security parameter deep on the canonical branch stays canonical after any rollback of at most that depth. The parameter is a variable; no number is fixed. |
| probable-cache | Reconciliation keeps only the probable items the current walk reached; the resulting known set equals the walk to the mints. Keeping an unreached item's state yields a known set holding a transaction outside the current walk: state from two branches. Compiled witness and refutation. |
| mutation-controls | Every new theorem has a mutated copy of the production source on which the unchanged proof fails, run in `./tools/check-model.sh`. |
| inherited-preservation | No inherited declaration, premise, scenario or control changes. |

## Suffix history from a kept item

As a terminal that already accepted the relevant history up to an item X and kept the state there, I
ask only for the history after X, fold it from the kept state and accept it when the fold rebuilds the
committed root at my selected point. When X is no longer on the chain at my selected point, I discard
it and every newer kept item back to the newest kept item that is, and ask for the history after that
one.

As a design reviewer, I run `lake exe lockness-sim history-suffix <scenario>` to see each statement and
its counterexamples.

| Requirement | Observable success |
| --- | --- |
| suffix-state | When the kept state is reached from the initial state over some relevant history, an accepted suffix rebuilds the honest state at the selected point, under the premises of the full-history state guarantee. No hash chain is needed. |
| suffix-sequence | When the relevant history is a hash chain (each relevant item names its predecessor's id, ids bind items, a reached state commits to the id of its last item) and the suffix's first relevant item names X and each next one names its predecessor, the kept history followed by the suffix is the honest relevant history at the selected point. |
| suffix-refusal | A suffix that does not start at the kept item, or whose first relevant item does not name it, is refused at the selected point and never rebuilt. |
| suffix-counterexample | With the hash-chain premise removed, a suffix from another branch is accepted and the sequence is not the honest one. With the link check removed, a suffix that skips honest items is accepted. Compiled witnesses and refutations. |
| cached-item-rollback | Reconciliation asks, newest first, whether each kept item is on the chain at the selected point, discards every kept item newer than the newest one whose inclusion is confirmed, and folds the suffix from that one only. Under a sound inclusion check, the state used is that of an item on the chain at the selected point, and no state from two branches is combined. Keeping an excluded item and folding after it breaks this. |
| suffix-controls | Every new theorem has a mutated copy of the production source on which the unchanged proof fails, run in `./tools/check-model.sh`. |

## Anchor windows

As a terminal whose trusted anchors disagree near the tip, I take, for each command, the window of points
each anchor publishes on its current fork, keep only the points a set of trusted anchors accepted by my
agreement policy all publish, and select the newest of them.

As a design reviewer, I run `lake exe lockness-sim anchors <scenario>` to see each statement and its
counterexamples.

| Requirement | Observable success |
| --- | --- |
| view-sound | Every point of the chain view is published by every key of some set of trusted keys that the agreement policy accepts. |
| view-complete | Under an agreement policy that stays satisfied when trusted keys are added, every point all keys of an accepted set publish is in the view. Without that premise the statement fails (compiled counterexample). |
| view-non-empty | When some point lies in every trusted anchor's window and the whole trusted set is accepted, the view is not empty; selection then fails only on a tie between distinct newest points. |
| newest-common | The selected point is in the view and no point of the view is newer. Distinct points sharing the newest slot are refused, never chosen arbitrarily. |
| quorum-excludes-single | Under a policy that rejects every set of fewer than two keys, a point only one trusted anchor publishes is never in the view and never selected. Taking the union of windows, or counting an untrusted window, breaks this (compiled counterexamples). |
| windows-controls | Every new theorem has a mutated copy of the production source on which the unchanged proof fails, run in `./tools/check-model.sh`. |

Limit: the selected point is at most as fresh as the slowest anchor of the accepted set.

## Non-goals

The receipts page is a later documentation change; wire encodings (#17); concrete application folds; a
numeric depth; wiring the selected point into the act step.

## Evidence boundaries

Model evidence only; no client or provider implements these caches here.
