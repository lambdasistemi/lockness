# Delivery plan

## Strategy

Two independent modules beside the existing ledger and history modules. Shared types in
`Lockness/Types.lean` stay unchanged; each slice brings its own structures. Root acceptance in
context (`acceptContextRoot`) supplies the checking root, as in every inherited acceptance.

## Ordered slices

| Slice | Branch | Deliverable | Prerequisite |
| --- | --- | --- | --- |
| two-tree-root | feat/45-two-tree-root | TwoTree module, soundness theorem, refusals, counterexamples, mutation script, `two-tree` journeys | base eddb716 |
| lineage-completeness | feat/45-lineage-completeness (on two-tree-root) | Lineage module, completeness theorem, link checks, counterexamples, mutation script, `lineage` journeys | relevance definition confirmed |

Each slice is one squashed commit after review. Documentation of both on the model page lands in a
later documentation slice. CI runs `./tools/check-model.sh` and `./tools/check-docs.sh`; each slice
adds its journeys and mutation script as stages of `lean/checks/model.sh`.
