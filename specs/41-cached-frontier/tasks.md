# Ticket 41 task map

## Cached frontier

- [x] frontier-walk: graph walk with a terminal-chosen stop set, reached items recorded.
- [x] frontier-equivalence: prove the frontier walk plus reached cache equals the walk to the mints.
- [x] frontier-counterexamples: stop on a provider's statement hides a relevant transaction.
- [x] certain-cache: prove a point deeper than the security parameter survives a bounded rollback.
- [x] probable-cache: prove reconciliation keeps only reached items; keeping an unreached item combines branches.
- [x] frontier-controls: mutation script and journeys wired into the model gate.

## Suffix history and anchor windows

- [x] suffix-history: history answer with a start item, folded from a cached state, under the prefix-commitment premise.
- [x] cached-item-rollback: a cached item not on the chain at the selected point is discarded back to the newest one that is.
- [x] suffix-controls: mutation script and `history-suffix` journeys wired into the model gate.
- [x] anchor-windows: per-anchor windows intersected under the agreement policy; newest common point selected.
- [x] windows-controls: mutation script and `anchors` journeys wired into the model gate.
