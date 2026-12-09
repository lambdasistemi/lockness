# Chainpoint reads

As a terminal, I read ledger state at a chainpoint I name, make several dependent reads and paginate results at that one point, even while the provider follows new blocks, and every answer tells me the point it was read at. If the provider no longer holds that point, I receive a named refusal rather than a silently newer answer, and I ask again at a point it holds.

## Find a usable chainpoint

The terminal first intersects accepted anchor publications with the points the ledger provider reports holding (the `points` read) and its history coverage. It selects one network, chainpoint and compatible commitment scheme that satisfy its action policy, then reads at that exact point. The anchor continues publishing independently; it does not negotiate reads.

Availability can change between discovery and the read. A read at a point the provider holds is answered at that point. A read at a point it no longer holds is refused `unavailable-point`, with the network and the point. With no usable overlap, the terminal waits, changes provider or explicitly selects another acceptable chainpoint, and asks again. It never combines answers from different points or searches combinations of already-fetched data. The discovery wire format remains open; this step is required. See the [proof-composition sequence](../architecture/system.md#proof-composition).

## Read contract

Use **chainpoint** throughout Lockness. This corresponds to Cardano API's [`ChainPoint`](https://cardano-api.cardano.intersectmbo.org/cardano-api/src/Cardano.Api.Block.html#ChainPoint): either genesis or a slot number paired with a block-header hash. The network is separate context and every request names it, so the protocol binds it. A slot number alone does not identify a chainpoint across competing branches.

A request for state names the network and either a chainpoint or the tip. The answer states the network and the chainpoint it was read at, or that it was read at a tip the provider does not name. Nothing is kept between two reads: a terminal that wants several answers at one chainpoint names that chainpoint in each request, and each answer states it, so the terminal checks each one under the commitment it accepted for that chainpoint, whatever reads came before. A chainpoint names a chain position; the provider holds a chainpoint while a cursor at that position exists, and reports its held chainpoints with the seconds since each cursor last moved or jumped and when it next moves, exact in blocks and estimated in seconds. The terminal verifies results against its separately accepted commitment. A witness appears only on an answer that names its chainpoint, and is checked under the commitment accepted for that chainpoint. A request made at the tip may be answered at a chainpoint the provider names; the answer states that chainpoint and may carry a witness. A provider that cannot name its tip answers with the tip, and that answer carries none. Whether reads can be made at genesis remains a service-contract decision.

<!-- diagram: read -->
<div class="diagram"><a href="../diagrams/read.png?v=e253aac84ffd7126"><img src="../diagrams/read.png?v=e253aac84ffd7126" alt="A read names a chainpoint or the tip; the provider answers stating the network and the point, or refuses a chainpoint it does not hold or that retired before the read finished, and the client asks again at a held chainpoint." width="638" loading="lazy"></a></div>
<p class="diagram-links"><a href="../diagrams/read.png?v=e253aac84ffd7126">Open full size</a> · <a href="../diagrams/read.mmd?v=3d49a97e446561a8">Mermaid source</a></p>

A cursor that jumps retires the chainpoint it held. A read that finishes after its chainpoint retired is refused `unavailable-point` at the chainpoint asked, never answered from another one. The refusal is the whole outcome of that read; the terminal asks again at a held chainpoint. A read at the tip is never refused for its chainpoint.

Which chainpoints a ledger provider holds and how its cursors move are not fixed yet. The design must bound resource use without dropping a held chainpoint contrary to what the provider reports. A rollback does not turn a block hash into a different block. Whether the block of a chainpoint is still on the canonical branch is the terminal's own decision, made from its own chain view; it does not depend on what a provider holds, and a provider may still hold and answer a chainpoint the terminal has set aside. The refusal depends only on the provider's own availability: a read at a chainpoint the provider does not hold, including one retired while the read was running, is refused `unavailable-point` with the chainpoint asked, never answered from another one. Under the continued-ancestry hypothesis, with the consensus model admitting the present view, a point that is not canonical in the terminal's view never carries an external effect. Transaction construction does not read the chain, so a claim verified while the point was canonical may still be used to build a transaction, which Cardano revalidates against its actual ledger state; the terminal reads no new material at a chainpoint it has set aside. No automatic chainpoint substitution is allowed.

The reads by transaction identifier, the transactions and the lineage of an output, name no chainpoint in the request. They read the transaction archive, which is content-addressed, so a chainpoint adds nothing. Their answers state the provider's archive position at the time of the read, which binds no snapshot and carries no witness, and an identifier the archive does not hold is answered not found as of that position, never refused and never a proof of absence. The reads of the provider itself answer with the provider's tip.

## Storage separation

<!-- diagram: storage -->
<div class="diagram"><a href="../diagrams/storage.png?v=51eca68c01cf356a"><img src="../diagrams/storage.png?v=51eca68c01cf356a" alt="A read at a chainpoint is served from the index roots the provider holds for it; they resolve immutable content and supply membership witnesses for that chainpoint." width="346" loading="lazy"></a></div>
<p class="diagram-links"><a href="../diagrams/storage.png?v=51eca68c01cf356a">Open full size</a> · <a href="../diagrams/storage.mmd?v=f23c7e879210762e">Mermaid source</a></p>

Immutable content survives rollback. Chain-index membership and branch status determine which content belongs to the selected ledger state. Storing an object is not evidence that it is live or canonical.

Retained views may use persistent index nodes, shared snapshots, or an isolated overlay reconstructed using rollback information. The mechanism has not been chosen. A read-only RocksDB snapshot is not itself a writable rollback target, and [snapshot handles do not survive database restarts](https://github.com/facebook/rocksdb/wiki/Snapshot). A restart-surviving view needs a durable design, for example versioned nodes, persisted rollback overlays or separately retained [database checkpoints](https://github.com/facebook/rocksdb/wiki/Checkpoints). A RocksDB checkpoint is a storage mechanism, distinct from a Cardano chainpoint. Storage growth, write amplification, historical-read latency and session concurrency require measurement before choosing an implementation.

## History coverage before costing

Choose archive coverage before sizing or committing to ledger-provider operating costs. Retaining every transaction and selecting transactions by generic asset or address filters are different service offers; neither is assumed here. Both preserve complete transaction CBOR for the transactions they offer.

The contract must specify the starting chainpoint, selection rules, retention, backfill, referenced and spent-output resolution, and missing-coverage responses. A filter is sufficient only if a representative MPFS or Singular replay can obtain every dependency it needs, including transactions or outputs outside that filter. Serving reconstruction material does not by itself prove completeness.

Exit evidence is a declared coverage offer and a deterministic application replay that reproduces the authenticated application root. Measure that workload and its reference closure; do not assign a generic cost estimate to an unspecified archive. The [roadmap](../roadmap.md#specify-roots-reconstruction-and-settlement) makes this a prerequisite for engine sizing.

## Keep a record of a verified answer

As a terminal, keep what you need to show later that an answer was verified. The record of a verified answer retains every signature its policy required to accept the root, with the publication each signs, the keys and the messages. It never retains a reference to an anchor's listing: a listing sits with the anchor and can change after the answer was verified. The record proves that the trusted keys the policy required endorsed that root at that point at the time of verification. It never proves that the point is still canonical, because endorsement is a statement about the past and a rollback after it is possible. The [act step](../model/index.md#act-on-verdicts-and-settlement) reads the policy's settlement observation on the terminal's current chain view, and that gives canonicality only under the continued-ancestry hypothesis.

Not yet modelled: the record's shape on the wire and its retention by the terminal. How a terminal derives its chain view from what several anchors publish is modelled in [the chain view from anchor windows](../model/index.md#derive-the-chain-view-from-anchor-windows): the points whose trusted endorsers an agreement policy accepts, with the newest one selected, given each anchor's recent points as input. Assembling those windows from accepted anchor publications, and the act step's reading of the selected point, stay open.

## Decisions

| Chosen direction | Alternative | Reason |
| --- | --- | --- |
| Select a chainpoint before reading | Combine independently fetched latest responses | Avoid mixed chainpoints and trial-and-error matching. |
| Bounded held chainpoints, reported by the provider | Promise arbitrary historical views indefinitely | Make availability and storage commitments explicit. |
| Immutable content separate from chainpoint indexes | Roll payload storage backward for every query | Share content while restoring only references and commitments. |
| Every read names its network and, for state, its chainpoint; no session is opened | Open a session at a chainpoint, then read inside it | Nothing is kept between reads, so nothing is lost when a provider restarts or a connection drops, and each answer states the chainpoint it was read at. |
| Refuse a read at a chainpoint no longer held, or retired before the read finished, naming the chainpoint | Answer from the new branch or from another held chainpoint, or leave the outcome open | Point identity is kept, and a rolled-back point never becomes a different one. |
| A read at the tip is never refused for its chainpoint, and a witness appears only on an answer that names its chainpoint | Refuse a tip read, or let a witness stand for a point the answer does not name | A witness can only be checked under the commitment accepted for the chainpoint the answer states; an answer at the tip names none. |
| The archive reads name no chainpoint in the request and answer not found as of the answer's position | Bind them to a chainpoint | The archive is content-addressed; a chainpoint adds nothing. |
| Construction ignores whether the point is still canonical | Refuse construction at a point no longer canonical | Construction is allowed at any accepted point and asserts nothing about finality; Cardano revalidates the transaction. |
| A record of a verified answer keeps every signature the policy required and proves endorsement at that time only | Keep a reference to an anchor's listing, or treat the record as proof of continued canonicality | A listing can change or disappear, and a rollback after verification leaves the record true about the past and silent about the present. |

## Open questions

- What retention policy bounds storage and prevents resource exhaustion, and how do the cursors that hold chainpoints move?
- Which roots and indexes are captured atomically at a held chainpoint?
- Which wire format exposes anchor publications for the required discovery step? The held chainpoints themselves are reported by the `points` read.
- Which history/reference queries are bounded by the point, and how is incomplete archive coverage reported? The lower bound is modelled: a lineage or history walk goes back from the selected point until a path reaches an item of the terminal's own frontier, a mint, a transaction with no effective inputs, or inputs that do not carry the token, as the [cached frontier](../model/index.md#check-the-cached-frontier) states. A walk that starts from a kept item and extends to the new tip, and the rollback of a kept item by a membership query, are modelled in [suffix history from a kept item](../model/index.md#check-suffix-history-from-a-kept-item). Reporting incomplete archive coverage stays open, and so does the act step's reading of the chain view that [anchor windows](../model/index.md#derive-the-chain-view-from-anchor-windows) give.
- Which failures require retrying the same point, and which require explicit terminal selection of a new point?

The first formal design slice should model reads at a named chainpoint, the refusal of a chainpoint not held, rollback and retirement before optimizing physical storage.
