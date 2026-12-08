# Modules

| Module | Responsibility | Depends on |
| --- | --- | --- |
| Lockness.TwoTree | Two-tree scheme, membership answer and claim, verifyMember, acceptMember, honest-state premises, MemberSoundness statement | Types, Ledger, Completeness (KeyLayout), Context |
| Lockness.TwoTreeProofs | Proof of MemberSoundness for acceptMember, refusal lemmas | TwoTree |
| Lockness.Counterexamples.TwoTreeFixtures / TwoTreeRefutation | Honest fixture, one-tree combination, unhashed-leaf verifier, compiled witnesses, refutations | TwoTree, TwoTreeProofs |
| Lockness.Tests.TwoTree, Lockness.Sim.TwoTree | Examples by evaluation; `two-tree` journeys | fixtures |
| Lockness.Lineage | Output references, transaction bodies, served transactions, archive, walkLineage, honest-chain premises, LineageCompleteness statement | Types, Ledger |
| Lockness.LineageProofs | Proof of LineageCompleteness for walkLineage | Lineage |
| Lockness.Counterexamples.LineageFixtures / LineageRefutation, Tests.Lineage, Sim.Lineage | As for two-tree | Lineage |

Dependency direction: new modules import inherited ones, never the reverse. `Lockness.lean`,
`Main.lean` and `checks/model.sh` gain one entry per new module, subcommand and stage.
