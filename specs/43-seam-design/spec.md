# The chain-reading seam: design record

Issue: [#43](https://github.com/lambdasistemi/lockness/issues/43), parent #16. Data format: #46.
Base: eddb716.

## User stories

As an application developer (Singular, cardano-keri), I read `docs/design/seam.md` and learn the operations I may
call, what each answers, which evidence can back it, how it can be refused and what I may conclude from it,
whichever provider serves the session.

As a provider or seam implementer, I read the same page and learn what my implementation must accept: the
capability profile I declare, the session rules, the data format I serve, and the acceptance of the seam in
Haskell.

| Requirement | Observable success |
| --- | --- |
| operations-defined | Every operation has its inputs, answer shape, evidence kind and refusals, with the session rules of #7. |
| capabilities-and-binding | The capability profile and the session binding are defined; typed sessions and typed refusal at session opening are stated for the Haskell seam; data-dependent availability stays run-time refusals. |
| layer-zero | The page expresses a provider with no point binding and no evidence, and names `lambdasistemi/koios-lockness` as that provider serving the data format. |
| unbound-reads | The page states what a consumer may conclude from several reads of an unbound session, with cardano-keri's burned checkpoint as the example. |
| always-unverified | The tip is always unverified; freshness comes from the terminal's accepted anchor feed. Operations without a proof route stay in the seam. |
| evidence-types | Protocol parameters and network time have evidence types, served by no version-one provider. |
| version-one-state | Version one's state and evidence (two trees over one store of outputs, combined root), lineage walks without evidence, the transaction archive and the light-client cost are described. |
| capability-mapping | Each operation maps to the capability list as supported (theorem and proof route) or unsupported (reason, and what a consumer does instead). |
| haskell-seam | `lambdasistemi/haskell-lockness` is named with its acceptance against the operations and the data format. |
| singular-reconciled | Every difference between Singular's ledger-provider interface and the seam is adopted or named as a Singular change. |
| items-for-35 | The protocol-parameters and era-history commitments for the anchor shape, and asset-prefix completeness, are recorded as items for #35. |
| decisions-recorded | `docs/design/decisions.md` records the seam decisions, its evidence boundary and what remains unproved. |
| docs-gate | Speech companions and their hashes, narration clips, navigation and the rendered-page check are updated; `./tools/check-docs.sh` passes. |

## Non-goals

Implementing a provider, an index or the Haskell seam. The transport (#14). Questions about "ever" (#44). No
Lean change.
