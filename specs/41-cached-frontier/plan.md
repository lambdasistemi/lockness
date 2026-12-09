# Delivery plan

## Strategy

A graph walk beside the lineage walk of #45, reusing its references, bodies, served transactions and
link check. The frontier is the terminal's own list of verified transaction ids; the provider never
decides where a walk stops. The certain cache rests on the inherited rollback model
(`Lockness/Chain.lean`); the security parameter is a variable. No inherited declaration changes.

## Ordered slices

| Slice | Branch | Deliverable | Prerequisite |
| --- | --- | --- | --- |
| cached-frontier | feat/41-cached-frontier (on the lineage head) | Frontier module: walkGraph, equivalence, certain and probable caches, counterexamples, mutation script, `frontier` journeys | lineage completeness accepted |
| suffix-history | feat/41-suffix-history (from main) | Suffix module: suffix state and sequence soundness, refusal, cached-item rollback, counterexamples, mutation script, `history-suffix` journeys | cached-frontier merged |
| anchor-windows | feat/41-anchor-windows (on the suffix-history head) | Windows module: view soundness and completeness, non-emptiness, newest common point, quorum exclusion, counterexamples, mutation script, `anchors` journeys | suffix-history accepted |

Documentation of both on the design pages lands in a later documentation change. CI runs
`./tools/check-model.sh` and `./tools/check-docs.sh`; each slice adds its journeys and mutation script
as stages of `lean/checks/model.sh`.
