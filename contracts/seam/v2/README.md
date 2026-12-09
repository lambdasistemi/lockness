# Seam data format, version two

The objects a consumer and a provider exchange through the Lockness seam: the input and the answer of every
operation, the capability profile, the evidence an answer may carry, and the provider refusals. Every object is
CBOR. The format is defined in [`seam.cddl`](seam.cddl) and pinned by an example corpus that every implementation
decodes.

Version two has no session. Every read stands alone: a request names its network, and a read of state also names
the chain point it is asked at, or the tip. Every answer says its network and the point the provider read
at. There is nothing to open, keep or lose between two reads. Version one stays in [`../v1`](../v1) unchanged.

The format fixes shapes, not behaviour. Whether an answer is true is the terminal's check, never the format's;
proof bytes are opaque and their layout belongs to the index implementation. The transport is not part of this
format: it carries these objects unchanged.

## Layout

```text
contracts/seam/v2/
  seam.cddl                   the format
  README.md                   this file
  examples/
    manifest.json             every example, the rule it is checked against, the expected verdict
    valid/NAME.cbor           an object a decoder must accept
    valid/NAME.diag           its rendering in CBOR diagnostic notation
    invalid/NAME.cbor         an object a decoder must reject: a minimal change of a valid example
    invalid/NAME.diag         its rendering
```

A later format version is added beside this directory (`v3/`), never in place.

## What changed from version one

| Version one | Version two |
| --- | --- |
| an `acquire` operation opens a session, the `session` record answers it with a binding and a profile | no acquisition and no session record |
| every answer holds a `session-id` | no answer holds one |
| the `session-ended` refusal | removed, and nothing replaces it |
| a request holds only its operation's fields; the network is named once, at acquisition | every request holds `network` |
| a read of state is bound by the session's point | a read of state holds `at`, a point or the tip; every answer holds `network` and `at`, the point the provider read at |
| the profile is the second half of the session | `profile` is an operation of its own |
| nothing lists what a provider holds | `points` lists the held points and when each next moves |
| a `transactions` answer is an array of transactions; a `lineage` answer is an array that may be empty | each `transactions` entry is found or not found; a `lineage` answer is a walk or not found |

## Encoding conventions

Those of version one, unchanged:

- A record is a map with text keys, and the maps are closed: a key the CDDL does not name is rejected.
- A choice between alternatives is an array whose first element is a text tag, such as `["point", chain-point]`.
- Network is the network magic. A block hash and a transaction id are 32 bytes; a policy id and a script hash
  are 28 bytes; an asset name is at most 32 bytes.
- An output is a byte string: its bytes exactly as they appear inside the CBOR of the transaction that created
  it, whichever provider serves it. A transaction is a map of byte strings, one per component as its block holds
  it: `body`, `witnesses` and, when there is one, `auxiliary`, with `valid` (false exactly when the block lists the
  transaction among its invalid transactions). The transaction id is the blake2b-256 hash of `body`; an output's
  bytes are a slice of `body`. Nothing is ever re-encoded.
- Protocol parameters are a map with every Conway parameter, each integer bounded as the ledger's own CDDL bounds
  it; the source and revision are cited in `seam.cddl`.
- A `witness` is a non-empty array of evidence and is absent when an answer carries none. Only `outputs`,
  `protocol-parameters` and `network-time` answers admit the key.
- The examples are encoded deterministically (shortest integers, definite lengths, map keys in canonical order)
  so the binary and its rendering can be compared byte for byte. A decoder accepts any valid CBOR of the format.

New in version two:

- A request is a map holding `operation`, `network` and the operation's fields; an answer is a map holding
  `operation`, `network`, `at` and `value`.
- `at` is `["point", chain-point]` or `["tip"]`. In a request it is the point asked for, or the tip for a provider
  that cannot name points. In an answer it is the point the provider read at, or `["tip"]` when it read at a tip it does not
  name: for a state read the point asked, or the point a tip request resolved to; for an archive read the
  provider's archive position at the time of the read; for a provider read the provider's tip.

## Operations and their objects

Thirteen operations, in three classes.

| Class | Operation | Input rule | Answer rule | `at` of the request | Witness |
| --- | --- | --- | --- | --- | --- |
| State read | `outputs` | `outputs-request` | `outputs-answer` | request and answer | the four tree kinds, at a named point only |
| State read | `protocol-parameters` | `protocol-parameters-request` | `protocol-parameters-answer` | request and answer | `protocol-parameters` kind, at a named point only |
| State read | `network-time` | `network-time-request` | `network-time-answer` | request and answer | `era-history` kind, at a named point only |
| State read | `script-registered` | `script-registered-request` | `script-registered-answer` | request and answer | no |
| State read | `mint-record` | `mint-record-request` | `mint-record-answer` | request and answer | no |
| State read | `history` | `history-request` | `history-answer` | request and answer | no |
| State read | `inclusion` | `inclusion-request` | `inclusion-answer` | request and answer | no |
| Archive read | `transactions` | `transactions-request` | `transactions-answer` | none (the answer holds one) | no |
| Archive read | `lineage` | `lineage-request` | `lineage-answer` | none (the answer holds one) | no |
| Provider read | `tip` | `tip-request` | `tip-answer` | none (the answer holds one) | no |
| Provider read | `served-network` | `served-network-request` | `served-network-answer` | none (the answer holds one) | no |
| Provider read | `profile` | `profile-request` | `profile-answer` | none (the answer holds one) | no |
| Provider read | `points` | `points-request` | `points-answer` | none (the answer holds one) | no |

Every input has a valid example named `request-OPERATION` (`request-outputs-*` for the outputs queries), and
every answer a valid example named `answer-OPERATION` with a suffix where several are shown. The rules a decoder
starts from are the unions `request`, `answer` and `refusal`.

### State reads

A state read names the point it is asked at. An answer states the network and the point the read was made at (the point asked, or the point a tip request resolved to), so
a terminal checks it under the root it accepted for that point, whatever reads came before it. History is answered
up to the point, and inclusion results (not found, or included with their confirmations) are relative to it.

A provider that cannot name points answers every state read with `["tip"]`. Its answers then carry no witness: a
witness appears only on a state-read answer whose `at` names a point, and the CDDL rejects one at the tip
(`answer-outputs-at-tip-with-witness`, `answer-network-time-at-tip-with-witness`). A request made at the tip may be
answered at a point the provider names, and that answer may carry a witness.

### Archive reads

`transactions` and `lineage` read the transaction archive, which is content-addressed by transaction id, so they
name no point in the request. Their answers state the provider's archive position at the time of the read, which
binds no snapshot and carries no witness. `transactions` answers one entry per requested id, in order:
`["found", transaction]` or `["not-found"]`. `lineage` answers `["walk", [transaction, ...]]`, the transactions
walking back from the one that created `from` (the provider may stop anywhere, so the array is never a claim of
completeness), or `["not-found"]` when the archive does not hold that transaction. Not found means not found as of
the answer's point; it is an answer, never a refusal and never a proof of absence.

### Provider reads

- `tip` and `served-network` answer the values of version one, without a session identifier. The point of a provider
  read is the provider's tip.
- `profile` answers the capability profile: `version` 2, `binds-points`, `evidence` and `walks-lineage`. A profile
  that does not bind points serves no evidence kind; that is part of the CDDL.
- `points` answers a list, possibly empty, of held points. Each holds `point` (a chain point), `since-moved` (the
  seconds since the cursor holding it last moved or jumped) and `next-move`: `blocks`, the exact number of blocks
  until that cursor next moves, and `seconds`, an estimate at about twenty seconds per block. A cursor that
  advances every block, the tip and the stable point, has `blocks` 1. The size of a jump is not reported. A
  provider that does not bind points answers with an empty list.

A layer-zero provider is expressed by its profile: `binds-points` false, `evidence` empty
(`answer-profile-layer-zero`). Its state reads are answered at the tip and carry no witness.

### Refusals

A refusal is a map with a `refusal` tag. It answers a request instead of an answer.

| Refusal | Fields | When | Example |
| --- | --- | --- | --- |
| `unavailable-point` | `network`, `point` | a state read at a point the provider does not hold, or one that finishes after its point retired | `refusal-unavailable-point` |
| `wrong-network` | `asked`, `served` | a request naming a network the provider does not serve | `refusal-wrong-network` |
| `not-covered` | `operation` | an operation outside the provider's declared coverage, any of the thirteen | `refusal-not-covered`, `refusal-not-covered-points` |
| `unavailable` | `reason` | the provider cannot answer now | `refusal-unavailable` |

A read at the tip is never refused `unavailable-point`. The client retries a refused read at a point the provider
holds, which `points` lists. `no-root` and `evidence-failure` are outcomes a terminal computes; no refusal carries
them (`refusal-no-root`, `refusal-evidence-failure`). There is no refusal for a session ending
(`refusal-session-ended`).

### What the CDDL does not say

A decoder or the terminal checks these; CDDL cannot express them.

- An answer's `network` matches its request, and a state-read answer's `at` is the point asked (any point, or the
  unnamed tip, for a read at the tip).
- An `inclusion` or `transactions` answer has one entry per requested id, in order.
- A unit interval (a ratio in the protocol parameters, whose numerator is not above its denominator).
- That `evidence` of a profile lists a kind once.
- That a provider whose profile does not bind points answers every read at the tip and `points` with an empty list.
- That a witness proves what the answer says: the terminal's verdict is never part of the data.

## The corpus

[`examples/manifest.json`](examples/manifest.json) lists every example. For a valid example: its path, the CDDL
rule it is checked against, and a line saying what it shows. For an invalid example: the valid example it
changes (`base`), the change in one line, the reason a decoder must reject it, where the two differ
(`changed-at`, JSON pointers into the decoded object) and a fragment of the validator's report. The manifest also
lists `slices` (outputs that are byte-for-byte slices of a transaction held by another example),
`transaction-ids` and `state-reads`, the seven operations that name a point.

The invalid examples include, each a minimal change of a valid one: a request without `network`
(`request-tip-no-network`), a state read without `at` (`request-outputs-no-at`), an archive read with `at`
(`request-transactions-with-at`), an answer without `network` or without `at` (`answer-tip-without-network`,
`answer-transactions-without-at`), an answer with a session identifier (`answer-tip-with-session-id`), an outputs
answer at the tip with a witness (`answer-outputs-at-tip-with-witness`), a points entry without `next-move`
(`answer-points-entry-without-next-move`) and a profile of version 1 (`answer-profile-version-1`).

Each example has two renderings of one object: `NAME.cbor` is the binary and `NAME.diag` is CBOR diagnostic
notation, which is the source: regenerate the binaries after editing a rendering with
`./tools/check-cddl.sh --write`. The check proves the two agree byte for byte.

The byte strings of the examples are placeholders, except the two transactions and their outputs, which are the
real Conway transactions that [version one documents](../v1/README.md#the-corpus), with the same provenance and
the same bytes. They are the two found entries of `valid/answer-transactions`. The outputs of
`answer-outputs-at-tip` (outputs 0 and 2 of the first transaction, output 0 of the second) and of
`answer-outputs-at-point-witness` and `answer-outputs-asset-witness` (output 1 of the first) are slices of the
bodies, and each input names its transaction by the blake2b-256 hash of the body (the first is
`f9407619ea8e1eb2287fcbbec96e8cfe2db5649622ff342dbc71c8932cd6ce9a`). The manifest lists these under `slices`,
and lists under `transaction-ids` every place an id names one of the transactions. The other examples are
illustrations: the relations between their parts (a chain point, a mint, a history block) are not those of any
chain, except that an output entry naming one of the two transactions always carries the real slice. The
`auxiliary` bytes of `answer-transactions-auxiliary` are a placeholder.

## Running the check

```bash
./tools/check-cddl.sh
```

The check runs in the Nix environment pinned to nixpkgs `13043924aaa7375ce482ebe2494338e058282925`, and in hosted
CI and `just ci`. It checks version one and version two, each against its own CDDL and manifest, prints one line
per example and a summary per version, and exits 0 only when both pass. For version two all of this holds:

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
  from `seam.cddl`), every rule named `*-request`, `*-answer` or `*-refusal` is an alternative of its union, and
  every top-level rule has an example; `seam.cddl` defines each rule once, without `/=` or `//=` augmentation;
- every evidence kind of the `evidence-kind` rule is listed by a valid profile answer and is the `kind` of an
  evidence object in the `witness` of a valid answer whose operation admits it;
- the points census: the operations whose request rules hold `at` are exactly the seven state reads the manifest
  declares; every request rule holds `network`, and every answer rule holds `network` and `at`; the operations of
  the request union are exactly those `not-covered` names; every valid request holds `network`, and holds `at`
  exactly when it reads state; every valid answer holds `network` and `at`; a valid answer holds a witness only when it
  answers a state read and its `at` names a point; the valid state-read examples
  show both a point and the tip, for requests and for answers, and cover each of the seven; the valid refusals are
  exactly the four above; and no valid example holds a session identifier, a binding, an acquisition or a
  session-ended refusal;
- the derived mutants: from every valid request and answer the check derives the records the format forbids, and
  the example's own rule and its union must reject each. They are every request and every answer without
  `network`; every answer and every state-read request without `at`, and each with `at` set to `["latest"]`;
  every archive or provider request with `at`; and every answer that holds a witness with `at` set to the tip.
  So a rule that stops requiring `network` or `at`, takes a key its class excludes, or lets a witness stand at
  the tip fails by the example and the mutation, even when no listed invalid example names that rule.

The validator is the Ruby reference tool `cddl` with its `base64` dependency from the same nixpkgs revision.
`pycddl` is not used: it crashes or panics on the recursive output query. The validator's report is a partial
derivation, not a location: the declared `changed-at` and the accepted `base` are what establish why an example
is rejected; the fragment is a second, weaker witness.

Version one is checked by the same command, with the verdicts it always had.

## Pinning the corpus from another repository

The corpus is versioned with this repository. A provider or a client repository pins it by the commit of
`lambdasistemi/lockness` and the path `contracts/seam/v2`, for example:

```bash
git -C lockness show <commit>:contracts/seam/v2/examples/manifest.json
git -C lockness archive <commit> contracts/seam/v2 | tar -x
```

Record the commit next to the test that decodes the corpus. A test decodes every `valid` example (and, where
the implementation re-encodes, produces identical bytes for a record it builds from the same fields), and
rejects every `invalid` example; the manifest lists both sets and the rule for each. Moving to a later commit is a
deliberate change of the pin, reviewed as such.
