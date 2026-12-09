# Plan

Three pull requests, each mergeable alone.

1. **Format and design.** `contracts/seam/v2` (CDDL, corpus, manifest, README) beside an unchanged `v1`; the corpus check runs over both versions; the seam page, the chainpoints page, the decisions record and the constitution's chainpoint principle describe reads without sessions. Version one's README is the versioning rule: a later version is added beside, never in place.
2. **The Lean model.** Sessions leave the model: a provider answers a read at a point it holds, or refuses that point by name; the statements that depended on session lifetime are restated over point-bound reads, re-proved or refuted with a counterexample; the model page follows.
3. **Remaining pages.** The other pages that mention sessions (README, concepts, index, stories, architecture, trust and availability, roadmap) are revised with their speech companions.

The data model of version two is in [data-model.md](data-model.md).
