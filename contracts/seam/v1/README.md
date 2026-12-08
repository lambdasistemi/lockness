# Seam data format, version one

The objects a consumer and a provider exchange through the Lockness seam: the session with its binding and
capability profile, the input and the answer of every operation, the evidence an answer may carry, and the
provider refusals. Every object is CBOR. The format is defined in [`seam.cddl`](seam.cddl) and pinned by an
example corpus that every implementation decodes.

The format fixes shapes, not behaviour. Whether an answer is true is the terminal's check, never the format's;
proof bytes are opaque and their layout belongs to the index implementation. The transport is not part of this
format: it carries these objects unchanged.

## Layout

```text
contracts/seam/v1/
  seam.cddl                   the format
  README.md                   this file
  examples/
    manifest.json             every example, the rule it is checked against, the expected verdict
    valid/NAME.cbor           an object a decoder must accept
    valid/NAME.diag           its rendering in CBOR diagnostic notation
    invalid/NAME.cbor         an object a decoder must reject: a minimal change of a valid example
    invalid/NAME.diag         its rendering
```

A later format version is added beside this directory (`v2/`), never in place.

## Encoding conventions

- A record is a map with text keys, and the maps are closed: a key the CDDL does not name is rejected.
- A choice between alternatives is an array whose first element is a text tag, such as `["bound", point]`.
- Network is the network magic. A block hash and a transaction id are 32 bytes; a policy id and a script hash
  are 28 bytes; an asset name is at most 32 bytes.
- An output is a byte string: its bytes exactly as they appear inside the CBOR of the transaction that created
  it, whichever provider serves it. A transaction is a map of byte strings, one per component as its block holds
  it: `body`, `witnesses` and, when there is one, `auxiliary`, with `valid` (false exactly when the block lists the
  transaction among its invalid transactions). The standalone four-element transaction encoding is not used, so
  there is one validity flag. The transaction id is the blake2b-256 hash of `body`; an output's bytes are a slice
  of `body`. Nothing is ever re-encoded.
- Protocol parameters are a map with every Conway parameter, each integer bounded as the ledger's own CDDL bounds
  it (execution units and cost coefficients are 64-bit signed integers); the source and revision are cited in
  `seam.cddl`.
- An answer names its session (`session-id`). A `witness` is a non-empty array of evidence and is absent when an
  answer carries none. Only `outputs`, `protocol-parameters` and `network-time` answers admit the key.
- The examples are encoded deterministically (shortest integers, definite lengths, map keys in canonical order)
  so the binary and its rendering can be compared byte for byte. A decoder accepts any valid CBOR of the format.

## Operations and their objects

| Operation | Input rule | Answer rule | Witness | Valid examples | Rejected examples |
| --- | --- | --- | --- | --- | --- |
| acquire | `acquisition` | `session` | no | `acquire-latest`, `acquire-point`; `session-layer-zero`, `session-layer-zero-walks-lineage`, `session-bound`, `session-bound-later-evidence` (a profile that also lists `protocol-parameters` and `era-history`) | `session-layer-zero-with-evidence`, `session-layer-zero-with-later-evidence`, `session-block-hash-31-bytes`, `session-unknown-binding-tag`, `session-unknown-evidence-kind`, `session-unknown-key`, `session-missing-walks-lineage` |
| `outputs` | `outputs-request` | `outputs-answer` | the four version-one kinds | `request-outputs-*` (address, asset, policy, input, reference-script, any-of, nested); `answer-outputs-unbound`, `answer-outputs-bound-witness` (address-membership and address-completeness witnesses), `answer-outputs-asset-witness` (asset-membership and asset-completeness witnesses), `answer-outputs-empty` | `answer-outputs-asset-witness-missing-partner-root`, `request-any-of-empty`, `request-input-tx-id-31-bytes`, `answer-output-decoded`, `answer-witness-empty` |
| `protocol-parameters` | `protocol-parameters-request` | `protocol-parameters-answer` | `protocol-parameters` kind (later versions) | `answer-protocol-parameters`, `answer-protocol-parameters-witness` | `answer-protocol-parameters-wrong-witness-kind`, `answer-protocol-parameters-as-bytes`, `answer-protocol-parameters-missing-field`, `answer-protocol-parameters-zero-denominator`, `answer-protocol-parameters-ex-units-2-63`, `answer-protocol-parameters-cost-coefficient-2-63` |
| `tip` | `tip-request` | `tip-answer` | never | `answer-tip` | `answer-tip-with-witness` |
| `network-time` | `network-time-request` | `network-time-answer` | `era-history` kind (later versions) | `answer-network-time`, `answer-network-time-witness` | `answer-network-time-wrong-witness-kind` |
| `served-network` | `served-network-request` | `served-network-answer` | no | `answer-served-network` | `answer-served-network-with-witness`, `answer-missing-session-id` |
| `script-registered` | `script-registered-request` | `script-registered-answer` | no | `answer-script-registered` | |
| `mint-record` | `mint-record-request` | `mint-record-answer` | no | `answer-mint-record`, `answer-mint-record-null` (the provider has no mint record) | `answer-mint-record-negative-supply`, `request-asset-name-33-bytes`, `request-unknown-operation` |
| `history` | `history-request` | `history-answer` | no | `request-history`, `request-history-unbounded`, `answer-history` | `answer-history-with-witness`, `answer-history-empty-block` |
| `inclusion` | `inclusion-request` | `inclusion-answer` | no | `request-inclusion`, `answer-inclusion` (one result included, one not found) | `request-inclusion-no-ids` |
| `transactions` | `transactions-request` | `transactions-answer` | no | `request-transactions`, `answer-transactions`, `answer-transactions-auxiliary` | `answer-transactions-with-witness`, `answer-transactions-old-framing` |
| `lineage` | `lineage-request` | `lineage-answer` | no | `request-lineage`, `request-lineage-frontier`, `answer-lineage`, `answer-lineage-empty` | `answer-lineage-with-witness` |

Every operation has a valid input named `request-OPERATION` (`request-outputs-*` for the outputs queries). Every input is a map holding `operation` and the operation's fields, so a request is self-describing. The rules
a decoder starts from are the unions `request` (every input, acquisition included), `answer`, and `refusal`, and
the rule `session`.

A layer-zero provider is expressed by its profile: `binds-points` false, `evidence` empty (`session-layer-zero`).
Its sessions are unbound and its answers carry no witness. A profile that does not bind points serves no
evidence kind; that is part of the CDDL.

### Refusals

A refusal is a map with a `refusal` tag. It answers a request instead of an answer. The rejected examples are
`refusal-evidence-failure`, `refusal-no-root` and `refusal-not-covered-unknown-operation`.

| Refusal | Fields | Example |
| --- | --- | --- |
| `unavailable-point` | `network`, `point` | `refusal-unavailable-point` |
| `session-ended` | `session-id` | `refusal-session-ended` |
| `wrong-network` | `asked`, `served` | `refusal-wrong-network` |
| `not-covered` | `operation` | `refusal-not-covered` |
| `unavailable` | `reason` | `refusal-unavailable` |

`no-root` and `evidence-failure` are outcomes a terminal computes; no refusal carries them.

### What the CDDL does not say

A decoder or the terminal checks these; CDDL cannot express them.

- An `inclusion` or `transactions` answer has one entry per requested id, in order.
- A unit interval (a ratio in the protocol parameters, whose numerator is not above its denominator).
- That `evidence` of a profile lists a kind once.
- That a session's binding agrees with its profile.
- That a witness proves what the answer says: the terminal's verdict is never part of the data.

## The corpus

[`examples/manifest.json`](examples/manifest.json) lists every example. For a valid example: its path, the CDDL
rule it is checked against, and a line saying what it shows. For an invalid example: the valid example it
changes (`base`), the change in one line, the reason a decoder must reject it, where the two differ
(`changed-at`, JSON pointers into the decoded object) and a fragment of the validator's report. The manifest also
lists `slices`: outputs that are byte-for-byte slices of a transaction held by another example.

Each example has two renderings of one object: `NAME.cbor` is the binary and `NAME.diag` is CBOR diagnostic
notation, which is the source: regenerate the binaries after editing a rendering with
`./tools/check-cddl.sh --write`. The check proves the two agree byte for byte.

The byte strings of the examples are placeholders, except the two transactions and their outputs. They are real
Conway transactions: `test/fixtures/batch-measurement/packets/registrations-1/transaction.cbor` and
`test/fixtures/batch-measurement/packets/terminations-1/transaction.cbor` of `lambdasistemi/singular` at commit
`e980e86925fcdabf9185b1084c1629ab7d96464f`, built for a local development network (network magic 42). Each was
split into its body, witness set and validity by slicing the original bytes, without re-encoding; they are the two
entries of `valid/answer-transactions`. The outputs of `answer-outputs-unbound` (outputs 0 and 2 of the first
transaction, output 0 of the second) and of `answer-outputs-bound-witness` and `answer-outputs-asset-witness` (output 1 of the first) are slices of
the bodies, and each input names its transaction by the blake2b-256 hash of the body (the first is
`f9407619ea8e1eb2287fcbbec96e8cfe2db5649622ff342dbc71c8932cd6ce9a`). Output 0 is in the map form, output 2 in the
legacy array form. The manifest lists these under `slices`, and lists under `transaction-ids` every place an id
names one of the transactions (`request-transactions`, `request-inclusion`, `request-lineage`, the mint record, a
queried input). The other examples are illustrations: the relations between their parts (a chain point, a mint,
a history block) are not those of any chain, except that an output entry naming one of the two transactions always
carries the real slice. The `auxiliary` bytes of `answer-transactions-auxiliary` are a placeholder.

## Running the check

```bash
./tools/check-cddl.sh
```

The check runs in the Nix environment pinned to nixpkgs `13043924aaa7375ce482ebe2494338e058282925`, the revision
the documentation build already uses, and in hosted CI and `just ci`. It prints one line per example and a
summary, and exits 0 only when all of this holds:

- every file under `examples/` is in the manifest and every manifest entry has its two files;
- every rendering parses and encodes to exactly the bytes of its binary;
- every valid example is accepted and every invalid example rejected, by the rule the manifest names and by the
  union a decoder would use (`request`, `answer` or `refusal`), with the same verdict through both;
- every invalid example differs from its valid base exactly at the declared `changed-at`, the base is itself a
  valid example, and the validator's report contains the declared fragment;
- every slice is bytes of the `body` it names and its input is that body's hash and output index; every output
  entry in any example that names one of the corpus transactions carries that slice; every listed transaction id
  is the hash of the body it names;
- every alternative of the unions `request`, `answer` and `refusal` has a valid example (the unions are read
  from `seam.cddl`, whatever the order of the members of each rule), every rule named `*-request`, `*-answer` or
  `*-refusal` is an alternative of its union, and every top-level rule has an example.
- every evidence kind of the `evidence-kind` rule is listed by the profile of a valid session and is the `kind` of
  an evidence object in the `witness` of a valid answer whose operation admits it (`outputs` for the four
  version-one kinds, `protocol-parameters` and `network-time` for the two later kinds). The kinds and the admitting
  answers are read from `seam.cddl`, so a kind added without a profile example and an answer example fails the
  check and names the kind.
- `seam.cddl` defines each rule once, without `/=` or `//=` augmentation, so that the coverage check reads every
  alternative of a union where the union is written; an augmentation fails the check. The guard recognises an augmentation written on the
  same line as its rule name; a rule extended with `/=` or `//=` on a following line is not detected, so the
  coverage check of that union can then miss an alternative.

The validator is the Ruby reference tool `cddl` 0.12.9 with its `base64` dependency from the same nixpkgs
revision. `pycddl` is not used: at this revision it crashes or panics on the recursive output query.

The validator's report is a partial derivation, not a location. For a closed record that gains a key it names the
last member it tried. The declared `changed-at` and the accepted `base` are what establish why an example is
rejected; the fragment is a second, weaker witness.

## Pinning the corpus from another repository

The corpus is versioned with this repository. A provider or a client repository pins it by the commit of
`lambdasistemi/lockness` and the path `contracts/seam/v1`, for example:

```bash
git -C lockness show <commit>:contracts/seam/v1/examples/manifest.json
git -C lockness archive <commit> contracts/seam/v1 | tar -x
```

Record the commit next to the test that decodes the corpus. A test decodes every `valid` example (and, where
the implementation re-encodes, produces identical bytes for a record it builds from the same fields), and
rejects every `invalid` example; the manifest lists both sets and the rule for each. Moving to a later commit is a
deliberate change of the pin, reviewed as such.
