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

## Non-goals

The first part of #41 (suffix history from a cached state, rollback of a cached item by a membership
query, anchor windows, receipts) is a later slice; documentation pages; wire encodings (#17); concrete
application folds; a numeric depth.

## Evidence boundaries

Model evidence only; no client or provider implements these caches here.
