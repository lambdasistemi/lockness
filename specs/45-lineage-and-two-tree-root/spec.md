# Lineage completeness and the combined two-tree root

Issue: [#45](https://github.com/lambdasistemi/lockness/issues/45), parent #16, milestone V1.
Design source: #43, sections "State and evidence" and "History needs no evidence".
Base: eddb716 (main after #34).

## User stories

As a terminal reading version-one state, I accept a membership answer in the address tree or in
the asset tree against the one value my anchors sign per block, the hash of the two tree roots,
and the output it names is stored in the honest state at my selected point.

As a terminal reading history without evidence, I walk back by hash links from an output proven
live at my selected point to the mint of a token minted once in quantity one, and the walk gives
me exactly the transactions that carried the token: none missed, none invented.

As a design reviewer, I run `lake exe lockness-sim two-tree <scenario>` and
`lake exe lockness-sim lineage <scenario>` to see each guarantee and its counterexamples.

| Requirement | Observable success |
| --- | --- |
| two-tree-member-soundness | An answer accepted against the combined root, after root acceptance in context at the selected point, names an output stored in the honest ledger at that point under the requested key of the requested tree. Holds for both trees. Premises: honest root correspondence, the honest root is the combination of the honest tree roots, the combination binds both roots, leaf witnesses are sound against honest tree roots, honest leaves end at the hash of a stored output, the output hash binds, the object encoding is faithful. |
| two-tree-counterexamples | A combination that binds only one tree accepts a forged answer in the other tree. A leaf checked against the served output bytes instead of their hash accepts a forged output. Each has a compiled witness and a constructive refutation of the guarantee. |
| two-tree-refusals | A wrong point, a pair of tree roots whose combination is not the accepted root, a leaf that does not check, an output that does not decode to its own bytes: each gives refused evidenceFailure at the selected point. |
| lineage-completeness | A walk accepted from an output proven live at the selected point ends at the mint, and its transaction ids are exactly the ids of the valid honest transactions up to that point that output the token. Premises: body-hash collision resistance, inputs reference outputs of earlier valid honest transactions, an output is spent at most once, a valid transaction that outputs the token mints it or spends an input carrying it, the token is minted once in quantity one. |
| lineage-checks | The walk checks, on every link: the served body hashes to the id it was fetched by, the validity flag, the decoded body, that the followed output carries the token. A failed check gives refused evidenceFailure; exhausted fuel gives a refusal, never a partial acceptance. |
| lineage-counterexamples | With the body-hash check removed a substituted transaction is accepted; a walk that stops on a provider's statement instead of the mint misses a relevant transaction. Compiled witnesses and constructive refutations. |
| mutation-controls | Every new theorem has a mutated copy of the production source on which the unchanged proof fails, run by a check script in `./tools/check-model.sh`. |
| inherited-preservation | No inherited declaration, premise, scenario or control changes. |

## Non-goals

Questions about "ever" (#44); the cached frontier and caches (#41); wire encodings, the byte layout
of the combined root, tree internals; documentation pages (a later documentation slice, after the
design-record change merges); component repositories.

## Evidence boundaries

Lean proofs, simulator journeys and mutation controls are model evidence only. They do not establish
that any provider, index or anchor implements the scheme.
