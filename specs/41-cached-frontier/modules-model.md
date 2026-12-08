# Modules

| Module | Responsibility | Depends on |
| --- | --- | --- |
| Lockness.Frontier | GraphWalk, walkGraph, walkToMints, walkToFrontier, reconcile, certain depth, FrontierWalkEquivalence, CertainSurvivesRollback, ProbableReconciliation statements | Lineage, Chain |
| Lockness.FrontierProofs | Proofs of the three statements | Frontier |
| Lockness.Counterexamples.FrontierFixtures / FrontierRefutation | Split-and-merge fixture, provider-stop walk, keep-unreached reconciliation, witnesses, refutations | Frontier, FrontierProofs |
| Lockness.Tests.Frontier, Lockness.Sim.Frontier | Examples by evaluation; `frontier` journeys | fixtures |

New modules import inherited ones, never the reverse. `Lockness.lean`, `Main.lean` and
`checks/model.sh` gain one entry per new module, subcommand and stage.
