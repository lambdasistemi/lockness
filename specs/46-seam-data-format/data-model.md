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
| output | byte string, the output exactly as the ledger encodes it; never re-encoded |
| output entry | map: `input` (transaction input), `output` |
| transaction material | map: `tx` (byte string, the transaction exactly as it appears in its block: body, witness set, auxiliary data), `valid` (the block's validity flag) |

## Session

- `binding`: `["bound", chain point]` or `["unbound"]`.
- `capability-profile`: map `version` (the integer 1), `binds-points` (boolean), `evidence` (array of evidence
  kinds). A profile that does not bind points serves no evidence kind: `binds-points` false requires an empty
  `evidence`. This is the layer-zero profile.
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
| `protocol-parameters` | none | byte string, the ledger's encoding of the parameters | yes: `protocol-parameters` kind (later versions) |
| `tip` | none | map `slot`, `block-hash`, `height`, `block-time` (seconds) | never |
| `network-time` | none | map `system-start` (milliseconds since the Unix epoch), `eras` (non-empty array of era summaries) | yes: `era-history` kind (later versions) |
| `served-network` | none | network | no |
| `script-registered` | script hash | boolean | no |
| `mint-record` | asset | `null` or map `mint-tx` (transaction id), `spent` (array of transaction inputs), `supply` (integer) | no |
| `history` | map `asset`, optional `from-height`, optional `through-height` | array of history blocks | no |
| `inclusion` | non-empty array of transaction ids | array, one per id in order: `["included", chain point, confirmations]` or `["not-found"]` | no |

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

## Pending

The provider refusals and any operations version one adds beyond this table (transactions by id, lineage) are
decided before their rules are written.
