# Version-one seam data format

Issue: [#46](https://github.com/lambdasistemi/lockness/issues/46), parent #12, part of #43.
Base: eddb716.

## User stories

As a provider or seam implementer (`lambdasistemi/koios-lockness`, `lambdasistemi/haskell-lockness`), I run
`./tools/check-cddl.sh` and observe every valid example of the seam corpus accepted and every invalid example
rejected against the version-one CDDL. I decode the same corpus in my own test suite, so two implementations
agree on every object.

As a consumer developer, I read the corpus README and find, for each operation of the seam, the object it
answers with, an example of it, and the examples a decoder must reject.

| Requirement | Observable success |
| --- | --- |
| seam-objects-covered | The CDDL defines the session (with its binding and capability profile), the inputs of every seam operation, the answer of every seam operation, the evidence an answer may carry, and the provider refusals. |
| layer-zero-expressible | A capability profile with no point binding and no evidence kinds is valid; a session with an unbound binding is valid; an answer with no witness is valid for every operation. |
| evidence-where-routed | Only answers whose operation has an evidence kind may carry a witness. The tip answer never carries one. |
| opaque-ledger-bytes | Outputs, the components of transactions as they appear in blocks, and proofs are byte strings, never re-encoded fields. Protocol parameters and network time are maps the format defines, with no ledger bytes. |
| corpus-valid | At least one valid example per top-level object, including an answer of an unbound session with no witness. |
| corpus-invalid | Invalid examples that a decoder must reject, each a minimal change of a named valid example, with the change and the reason recorded; each is rejected by the validator for that reason. |
| corpus-readable | Every example has a human-readable rendering checked to match its binary form. |
| stable-layout | The CDDL and the corpus live under one stable versioned path with a README of its layout. |
| hosted-check | A CDDL validator from the pinned Nix environment validates every example in a hosted CI step and in `just ci`. |

## Non-goals

The transport (#14). Anchor publications and application answers (#12's remaining objects). Questions about
"ever" (#44). The design page of the seam (#43), which follows this format. No code for any component.

## Limits

Proof bytes are opaque: their format belongs to the index implementations. The format fixes shapes, not
provider behaviour; whether an answer is true is the terminal's check, never the format's.
