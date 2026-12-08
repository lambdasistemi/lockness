# Data model

Encoding decisions for the version-one seam format. Every object is CBOR. Records are maps with text keys.
Choices between alternatives are arrays whose first element is a text tag. Names below are the CDDL rule
names and map keys.

## Shared values

| Value | Encoding |
| --- | --- |
| network | unsigned integer, the network magic |
| block hash, transaction id | byte string of 32 bytes |
| policy id, script hash | byte string of 28 bytes |
| asset name | byte string of at most 32 bytes |
| asset | map: `policy`, `name` |
| address | byte string, the ledger's address bytes |
| chain point | map: `slot` (unsigned), `block-hash` |
| transaction input | map: `tx-id`, `index` (unsigned) |
| output | byte string: the output's bytes exactly as they appear inside the CBOR of the transaction that created it, whichever provider serves it; never re-encoded |
| output entry | map: `input` (transaction input), `output` |
| transaction material | map: `body`, `witnesses` and optional `auxiliary` (byte strings: each component exactly as it appears in its block, where the body, the witness set and the auxiliary data sit in separate collections), `valid` (boolean: false exactly when the block lists the transaction among its invalid transactions). The transaction id is the hash of `body`; an output's bytes are a slice of `body`. There is no second validity flag: the standalone four-element transaction encoding is not used |

## Session

- `binding`: `["bound", chain point]` or `["unbound"]`.
- `capability-profile`: map `version` (the integer 1), `binds-points` (boolean), `evidence` (array of evidence
  kinds), `walks-lineage` (boolean: whether a `lineage` answer may go beyond the first link, so a consumer knows
  before reading whether one round trip can serve a whole lineage). A profile that does not bind points serves no
  evidence kind: `binds-points` false requires an empty `evidence`. That, with either `walks-lineage`, is the
  layer-zero profile.
- `acquisition` (the input of acquire): map `network`, `at`: `["latest"]` or `["point", chain point]`.
- `session` (the answer of acquire): map `session-id` (text), `network`, `binding`, `profile`.

## Evidence

- Evidence kinds of version one: `address-membership`, `address-completeness`, `asset-membership`,
  `asset-completeness`. Kinds defined for later versions and served by no version-one provider:
  `protocol-parameters`, `era-history`.
- `evidence`: map `kind`, `partner-root` (32 bytes: the root of the other tree, so the terminal recomputes the
  combined root of the two trees from the proven one; absent for the later-version kinds), `proof` (opaque byte
  string; its format belongs to the index implementation).
- `witness`: a non-empty array of evidence. Absent when the answer carries none.

## Answers

An answer is one map: `operation` (text tag), `session-id`, `value`, and, only for the operations listed as
evidence-capable, an optional `witness`. Every answer is bound to its session; the session's binding says
whether it is bound to a point. An answer on an unbound session may carry a witness; the terminal never checks
it (the verdict model), so the format does not forbid it.

| Operation | Input | Answer value | Witness allowed |
| --- | --- | --- | --- |
| `outputs` | `output-query` | array of output entries | yes: the four version-one kinds |
| `protocol-parameters` | none | map of the protocol parameters in force, every field defined by the CDDL (no ledger bytes), each integer field bounded as the ledger's own CDDL bounds it | yes: `protocol-parameters` kind (later versions) |
| `tip` | none | map `slot`, `block-hash`, `height`, `block-time` (seconds) | never |
| `network-time` | none | map `system-start` (milliseconds since the Unix epoch), `eras` (non-empty array of era summaries) | yes: `era-history` kind (later versions) |
| `served-network` | none | network | no |
| `script-registered` | script hash | boolean | no |
| `mint-record` | asset | `null` or map `mint-tx` (transaction id), `spent` (array of transaction inputs), `supply` (unsigned integer: the asset's current total supply) | no |
| `history` | map `asset`, optional `from-height`, optional `through-height` | array of history blocks | no |
| `inclusion` | non-empty array of transaction ids | array, one per id in order: `["included", chain point, confirmations]` or `["not-found"]` | no |
| `transactions` | non-empty array of transaction ids | array, one per id in order, of transaction material | no |
| `lineage` | map `from` (transaction input of an output), `frontier` (array of transaction ids) | array of transaction material, walking back from the transaction that created `from` toward its mint; the provider may stop anywhere: at a frontier id, at a mint, or after the first link; never a completeness claim | no |

- `output-query`: `["address", address]`, `["asset", asset]`, `["policy", policy id]`, `["input", transaction
  input]`, `["reference-script", script hash]`, `["any-of", non-empty array of queries]`, `["all-of", non-empty
  array of queries]`.
- era summary: map `start` and `end` (each a bound: `time` in milliseconds relative to the system start, `slot`,
  `epoch`; `end` may be `null` for the current era), `epoch-size`, `slot-length` (milliseconds), `safe-zone`
  (slots).
- history block: map `height`, `point` (chain point), `transactions` (non-empty array of historical
  transactions). Historical transaction: transaction material plus `spent` and `references` (arrays of output
  entries resolving every spent and referenced input).

Every input object is a map `operation` plus the operation's input fields, so a request is self-describing too.

## Refusals

A provider refusal is one map: `refusal` (text tag) and its fields. It answers a request instead of an answer.

| Refusal | Fields | When |
| --- | --- | --- |
| `unavailable-point` | `network`, `point` | acquisition at a named point the provider does not serve; any read on a bound session that expired, was released or was abandoned (it echoes the session's point) |
| `session-ended` | `session-id` | the same for an unbound session, which has no point to echo |
| `wrong-network` | `asked`, `served` | acquisition on a network the provider does not serve |
| `not-covered` | `operation` | any operation whose answer the provider's declared coverage does not include: a query by asset or policy without an asset index, a transaction outside its archive, a height range outside its retained history |
| `unavailable` | `reason` (text) | the provider cannot answer now; availability, never evidence |

An empty result inside coverage is an answer, never a refusal; a provider never answers `[]` for a query it
cannot cover. `no-root` and `evidence-failure` are outcomes the terminal computes; no refusal object carries them.
