# Modules

| Module | Responsibility | Depends on |
| --- | --- | --- |
| Lockness.Frontier | GraphWalk, walkGraph, walkToMints, walkToFrontier, reconcile, certain depth, FrontierWalkEquivalence, CertainSurvivesRollback, ProbableReconciliation statements | Lineage, Chain |
| Lockness.FrontierProofs | Proofs of the three statements | Frontier |
| Lockness.Counterexamples.FrontierFixtures / FrontierRefutation | Split-and-merge fixture, provider-stop walk, keep-unreached reconciliation, witnesses, refutations | Frontier, FrontierProofs |
| Lockness.Tests.Frontier, Lockness.Sim.Frontier | Examples by evaluation; `frontier` journeys | fixtures |
| Lockness.Suffix | SuffixAnswer, kept item, hash-chain links, inclusion check, verifySuffix, acceptSuffix, reconcileKept; suffix and rollback statements | History |
| Lockness.SuffixProofs | Proofs of the suffix and rollback statements | Suffix, HistoryProofs |
| Lockness.Counterexamples.SuffixFixtures / SuffixRefutation | Two-branch fixture, head-free state, unlinked suffix, keep-excluded reconciliation, witnesses, refutations | Suffix, SuffixProofs |
| Lockness.Tests.Suffix, Lockness.Sim.Suffix | Examples by evaluation; `history-suffix` journeys | fixtures |
| Lockness.Windows | AnchorWindow, endorsers, chainView, selectPoint; view and selection statements | Root |
| Lockness.WindowsProofs | Proofs of the view and selection statements | Windows |
| Lockness.Counterexamples.WindowsFixtures / WindowsRefutation | Agreeing, lagging, single-publisher, disjoint, untrusted and tie windows; union view; non-monotone agreement; witnesses, refutations | Windows, WindowsProofs |
| Lockness.Tests.Windows, Lockness.Sim.Windows | Examples by evaluation; `anchors` journeys | fixtures |

New modules import inherited ones, never the reverse. `Lockness.lean`, `Main.lean` and
`checks/model.sh` gain one entry per new module, subcommand and stage.
