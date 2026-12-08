# The chain-reading seam

As an application developer (Singular, cardano-keri), I write my chain reads once against the seam's operations. I choose the provider when I open a session: koios-lockness, whose answers stay unverified, or a Lockness ledger provider, whose answers are checked against an anchor root I accept. My application code does not change, and no answer is ever reported as verified without its evidence.

As a provider or seam implementer, I read the same page and learn what my implementation must accept: the capability profile I declare, the session rules, the data format I serve and the acceptance of the seam in Haskell.

## Who reads through the seam

Singular and cardano-keri read the chain only through the seam, in its Haskell form, the repository `lambdasistemi/haskell-lockness`. Providers serve the Lockness data format: `lambdasistemi/koios-lockness` is the first, a layer-zero provider over Koios; a Lockness ledger provider follows, with evidence; any third party can serve the same format, so providers are interchangeable. The seam's operations and its data format are Lockness contracts, written in the [CDDL of version one](https://github.com/lambdasistemi/lockness/blob/main/contracts/seam/v1/seam.cddl), with an example corpus (issue #46). How a consumer sends an operation to a provider is the transport, which is deferred to issue #14: until it is defined, the shared types are the contract. Verification depends only on the data and its evidence, never on the transport.

<!-- diagram: seam -->
<div class="diagram"><a href="../diagrams/seam.png?v=6acff3494aa55f19"><img src="../diagrams/seam.png?v=6acff3494aa55f19" alt="Applications reach providers through the seam in Haskell; providers answer in the Lockness data format; the terminal combines each answer with roots from anchors and classifies it as verified, unverified or refused." width="444" loading="lazy"></a></div>
<p class="diagram-links"><a href="../diagrams/seam.png?v=6acff3494aa55f19">Open full size</a> · <a href="../diagrams/seam.mmd?v=3830048ebf3a685e">Mermaid source</a></p>

The diagram reads from the application down to the answer's classification. The application asks for operations through haskell-lockness, which sends requests in the data format to whichever provider the session was opened on. The provider answers with an optional evidence object, or refuses. The terminal combines the answer with the roots and the freshness feed of its own anchors, then classifies the answer as verified, unverified or refused. The provider never sees a verdict, and the verdict is never part of the data.

Singular's own ledger-provider interface is where the seam starts: a session acquired at one point, then reads within it. Lockness takes that shape, gives it one data format and one set of rules, and designs the proofs behind it. Two descriptions of one boundary would drift; this page is the description.

## Sessions, binding and the capability profile

Providers differ in two capabilities: binding a session to a chain point, which is taking a snapshot, and serving evidence, of which kinds. A provider declares them in its capability profile: whether it binds points (`binds-points`), which evidence kinds it serves (`evidence`), and whether a lineage answer may go beyond the first link (`walks-lineage`). A session carries its binding: bound to a slot and block hash, or unbound. A profile that does not bind points serves no evidence kind. The profile and the binding are data in the data format and types in the Haskell seam.

- **In the data format** they are data: the profile the provider declares, the binding of each session, and an optional witness on every answer.
- **In the Haskell seam** they are types. A session is typed by the profile its provider declares, so code written for any provider cannot assume a snapshot or evidence. A consumer that requires either gets a typed refusal when the session is opened, before any read. Singular's interface already does this for evidence, with a witness type parameter whose Koios instance is the empty type; point binding becomes a type parameter beside the witness type.
- **Data-dependent availability** stays a run-time answer or an explicit refusal: which points a provider retains, what its coverage includes, when a lease expires. A type cannot say these, because they change while the session is open.

The session rules are those of [chainpoint sessions](chainpoints.md). A session requested at a point either becomes active or is refused as unavailable; an active session serves repeated reads, then expires, is closed or is abandoned when its selected block leaves the canonical branch. Acquisition never substitutes another point: the session's point is the requested one, a theorem of the model (`acquire_no_substitution`, in [the session section of the model](../model/index.md#acquire-the-selected-session)). A read on an expired, closed or abandoned bound session is refused `unavailable-point` and carries the session's own point. An unbound session has no point to carry, so its reads are refused `session-ended`.

## The operations

An application has twelve things it can ask. The first opens a session at the latest point or at a named point on a named network. The rest are reads within that session: outputs by query, protocol parameters, the tip, network time, the network the provider serves, whether a script is registered, the mint record of an asset, an asset's history over a height range, the inclusion of named transactions, transactions by identifier, and the lineage of an output.

The outputs operation takes one of seven query forms: outputs at an address, holding an asset, holding any asset of a policy, at a transaction input, carrying a reference script, and a union (any-of) or an intersection (all-of) of other queries. The next table gives each operation's inputs, the rule of the data format its answer follows, the evidence kind it can carry in version one, and its refusals beyond the ones every read can receive, which the next section lists.

| Operation | Inputs | Answer (rule of the data format) | Evidence kind in version one | Refusals of its own |
| --- | --- | --- | --- | --- |
| acquire | network; the latest point or a named chain point | `session` | none | `unavailable-point`, `wrong-network`, `unavailable` |
| outputs | an output query | `outputs-answer`: output entries, each a transaction input and the output's exact bytes | address membership or completeness, asset membership or completeness | none |
| protocol-parameters | none | `protocol-parameters-answer` | none: the kind `protocol-parameters` is defined and served by no version-one provider | none |
| tip | none | `tip-answer`: slot, block hash, height, block time | none, never | none |
| network-time | none | `network-time-answer`: system start and era summaries | none: the kind `era-history` is defined and served by no version-one provider | none |
| served-network | none | `served-network-answer` | none | none |
| script-registered | a script hash | `script-registered-answer` | none | none |
| mint-record | an asset | `mint-record-answer`: minting transaction, inputs it spent, current supply, or null | none | none |
| history | an asset; optional first and last height | `history-answer`: blocks with their transactions and resolved inputs | none | none |
| inclusion | transaction identifiers | `inclusion-answer`: one result per identifier, included with a chain point and confirmations, or not found | none | none |
| transactions | transaction identifiers | `transactions-answer`: one transaction per identifier, in order | none | `not-covered` for an identifier outside the archive |
| lineage | an output; the frontier the consumer already holds | `lineage-answer`: the transactions walking back from the one that created the output | none | none |

Every answer carries an optional evidence object, and the terminal classifies it as verified, unverified or refused, as the [verdict layer](../model/index.md#classify-verdicts) defines. The verdict is never part of the data. Answers are bound to the session's selected point, so the terminal can check them under the root it accepted for that point, and the [operating context](../model/index.md#bind-the-operating-context) binds the network. Submitting a transaction stays outside the seam: it is not a read and it does not belong to a session.

## Provider refusals

A provider refuses in five ways, and only these five. A refusal answers a request instead of an answer.

| Refusal | When it applies |
| --- | --- |
| `unavailable-point` | Acquisition at a named point the provider does not serve; any read on a bound session that expired, was released or was abandoned. It carries the point. |
| `session-ended` | The same reads on an unbound session, which has no point to carry. |
| `wrong-network` | Acquisition on a network the provider does not serve; it carries the asked and the served network. |
| `not-covered` | An operation whose answer the provider's declared coverage does not include. |
| `unavailable` | The provider cannot answer now. This is availability, never evidence. |

A provider that cannot cover a query refuses it `not-covered`. It never answers an empty list for a query it cannot cover. An empty result inside the provider's coverage is an answer, and whether it proves absence is the terminal's classification from the evidence, which is none for a layer-zero provider. This matters to cardano-keri: its "not registered" answer depends on an empty result that is an answer and not a refusal in disguise.

Two outcomes are not refusals of a provider. `no-root` and `evidence-failure` are outcomes the terminal computes, from the roots it accepted and the evidence it checked; no provider sends them. Issue #12's refusal map is recorded as the terminal's outcome set, not as something a provider sends.

## The layer-zero provider

Koios cannot bind a session to a point: every read answers at whatever tip Koios has, so several reads in one session may see different tips. It returns no evidence. It is still a valid, first-class provider, and the seam expresses it honestly. Its profile has `binds-points` false and no evidence kinds. It refuses a named point, its sessions are unbound, and every answer has no witness. The terminal classifies everything it reads from a layer-zero provider as unverified, for the reason that the session is unbound or that no witness came with the answer. The model has this as `unbound_only_unverified`, in [the verdict section](../model/index.md#classify-verdicts).

`lambdasistemi/koios-lockness` is that provider: it reads Koios and serves Lockness answers in the data format. Singular's Koios provider already behaves this way at revision 7d2baa05.

## Reading an unbound session several times

Each read of an unbound session is a separate unverified observation at a point the provider does not name. No two reads are known to be at the same point or in order, so nothing follows from combining them that does not follow from each alone, and an absence in one read does not contradict a presence in another. For cardano-keri, a burned checkpoint must not reappear as live because two reads saw different tips.

An application keeps its own model's permanent facts. A fact its model makes irreversible stays established once observed. In cardano-keri's registry a checkpoint that reached its terminal state is permanent: Singular's model proves it as `step_preserves_terminal`. A later read that shows the checkpoint live is a read at an older tip, never a revival. That conclusion is never verified in version one, because it rests on unverified reads.

## Operations without a proof route

Decision, recorded in issue #43: an operation without a proof route stays in the seam, with answers that are always unverified, whatever the provider. A proof route moves an operation out of this class.

- **The tip stays always unverified.** An anchor endorses that a point exists with its root. Nothing proves a point is the latest, because a provider can always withhold newer blocks. A terminal's freshness comes from its own anchor feed, the newest publication it accepted, never from a provider's tip. The data format forbids a witness on the tip answer.
- **Protocol parameters carry evidence.** They change only at epoch boundaries, so an anchor can commit to their hash once per epoch. The evidence kind is `protocol-parameters`.
- **Network time carries evidence.** Network time converts slots to wall-clock time for transaction validity intervals. It is fixed by the system start and the era history, which changes only at hard forks, so consumers expect the same answer from every provider. The evidence kind is `era-history`.

Both evidence kinds are defined in the data format and served by no version-one provider, because the anchor does not yet publish the commitments they need. Until it does, a consumer reads protocol parameters and network time unverified.

## Version one: state and evidence

The first Lockness provider covers only what Singular and cardano-keri need. Its evidence is the UTxO set, as cardano-utxo-csmt keeps it, with two indexes.

The state at a chain point is the UTxO set. It is committed as two trees over one store of outputs. The address tree is keyed by address and gives membership and completeness of an address. The asset tree is keyed by asset, with the policy as prefix, and gives membership, absence and uniqueness of an asset anywhere and every asset of a policy. The asset tree holds only outputs carrying native assets, one leaf per output and asset; outputs holding only ADA are not in it. Each output is stored once, and both trees end at its hash. The anchor signs one value per block, the hash of the two roots, computed from its own node.

Lookups by transaction input or by reference script use the address tree, and the terminal checks the script hash itself. Each evidence object carries the other tree's root (`partner-root`), so the terminal recomputes the combined root from the one root it was given a proof for.

Each provider chooses which points it retains and advertises them: every block of its fork, or samples. The terminal picks a point its anchors endorsed and the provider retains.

## History without evidence: lineage walks

Every historical fact Singular and cardano-keri read is reached by walking a lineage back from an output proven live at the selected point. A transaction identifier is the hash of its body, a body names its inputs by identifier, and a later valid transaction proves its inputs existed. For a token minted once in quantity one, the lineage from the live output to the mint is complete by construction. The client checks every link, including each transaction's validity flag.

The `transactions` and `lineage` operations therefore serve plain material, with no evidence and never a completeness claim. The provider serves transactions by identifier and may keep its own unproven indexes, from transaction to block, from asset to the transactions that moved it, and from output to the transaction that spent it, so that it can answer a whole lineage in one round trip. It may stop anywhere, and the client continues with `transactions`. The profile's `walks-lineage` tells a consumer before reading whether one round trip can serve a lineage.

A client that keeps a frontier of verified transaction ids stops the walk only on reaching a frontier item or a mint. A provider's statement that the client is up to date proves nothing; the form is that of issue #41.

Uniqueness holds for cardano-keri. Every lineage cardano-keri walks starts at a single mint of quantity one, checked in the Singular model it pins at revision d69ab005. A key moves only from unknown to active to terminal (`refusal` in `lean/Singular/Model/Fold.lean`). Terminal is permanent (`step_preserves_terminal`). At most one active token exists per key (`Consistent`). The registry state token is named from a seed input its minting transaction spends. A different registry is a different policy, so a separate lineage.

Questions about "ever" are left out: whether an asset was ever minted, every transfer ever made, whether a name is fresh. None of them is answered by state at a point or by lineage walks, and version one does not serve them; they are deferred to issue #44.

## The transaction archive

The largest store is the provider's archive of transactions, served by identifier for lineage walks. It needs no proofs, because the client checks every transaction through the hash links. It is immutable once deeper than the security parameter, so it is content-addressed, cacheable and shareable between providers. A provider may serve it as an index over its own node's blocks, from transaction identifier to block point, instead of a second copy, or keep a copy filtered by policy or address and advertise that coverage.

Transactions are stored as they appear in blocks: redeemers sit in the witness set, committed by the body's script-data hash, and the validity flag is the block's. Coverage is declared, and a transaction outside it is refused `not-covered`; a missing transaction is never a gap in the answer.

## What a light client costs

A client that reads only current state needs one proof per query at the selected point and keeps nothing. A client that reads history keeps a frontier of verified transaction ids and walks, on each query, only the links its queries reach that are newer than its frontier. With a certain frontier deeper than the security parameter, that is the application's own activity inside the rollback window. Its cold start walks the whole lineage once.

## Mapping to the capability list

Each operation maps to the capability list as supported, with the theorem and the proof route, or as unsupported, with the reason and what a consumer does instead: read the answer unverified, or refuse. Outputs split by query form and by guarantee: membership, completeness, uniqueness and absence. The first table below covers every operation; the second covers the reads cardano-keri needs. In both, a theorem name refers to [the model](../model/index.md).

| Read | Status | Theorem and proof route, or reason and what a consumer does |
| --- | --- | --- |
| Outputs at an address, membership | Supported | `verifyLedger_sound`; address tree, combined root |
| Outputs at an address, completeness | Supported | `accept_entries_sound` under `CompletenessSound`; address prefix in the address tree |
| Outputs holding an asset or a policy, membership | Supported | Asset tree, combined root |
| Outputs holding an asset or a policy, completeness, uniqueness and absence | Supported once the asset key layout is fixed | `verifyLedger_required_complete_sound` and `accept_entries_sound` on the asset or policy prefix, under `CompletenessSound` and `AssetKeyLayout`; the layout is an item for issue #35 and lambdasistemi/cardano-utxo-csmt#242 |
| Outputs at a transaction input | Supported | Membership in the address tree; the terminal checks the input in the key |
| Outputs carrying a reference script, existence | Supported | Membership; the terminal checks the script hash |
| Outputs carrying a reference script, non-existence | Unsupported | Issue #39; the consumer treats an empty answer as not found by this provider |
| Any-of and all-of | As their members | A union or an intersection is complete only if every member is |
| protocol-parameters, network-time | Unsupported in version one | No anchored commitment yet; the consumer reads them unverified, since a wrong value only makes the ledger reject the transaction (construction on unverified data, issue #10); later supported by the per-epoch commitments, an item for issue #35 |
| tip | Unsupported always | No route proves a point is the latest; freshness comes from the anchor feed |
| served-network | Unsupported as a provider claim | The terminal's operating context binds the network (`out_of_context_refused`, issue #30) |
| script-registered | Unsupported in version one | The stake class of issue #35, lambdasistemi/cardano-stake-csmt; the consumer reads it unverified |
| mint-record | Unsupported as an answer | Verified route: outputs holding the asset with asset evidence, then the lineage to the mint checked by hash links; supply from asset completeness |
| history | Unsupported per item | Verified route: proof-free history against the application root (`accept_history_state_sound`, issue #34; suffix form, issue #41) |
| inclusion | Unsupported in version one | No transaction tree. A transaction whose created output is proven live is included at or before the selected point; confirmations stay unverified; settlement is the terminal's own observation (issue #10) |
| transactions, lineage | No evidence needed | Each transaction is checked by its identifier, the hash of its body, and each link by the inputs it names; supported as proof-free material under hash collision resistance |

### Reads cardano-keri needs

The registry reads one checkpoint per identifier, the list of live checkpoints and the endpoint board, payers' outputs, outputs by reference, published reference scripts, how its state token was minted, its request and state history, the inclusion of a transaction, the selected point and its time, fees, and whether a script credential is registered. The table says which of these Lockness supports.

| What cardano-keri reads | Operation | Guarantee needed | Status |
| --- | --- | --- | --- |
| The checkpoint of one identifier | outputs holding the checkpoint asset | membership; uniqueness; absence, to report "not registered" | Membership supported. Uniqueness and absence supported under `CompletenessSound` and `AssetKeyLayout` once the asset key layout is fixed (issue #35, cardano-utxo-csmt#242); until then they are read unverified |
| The list of live checkpoints | outputs at the checkpoint address | completeness of the address set | Supported: address-prefix completeness |
| The endpoint board | outputs at the board marker address | completeness, since a hidden entry changes the watchability grade | Supported: address-prefix completeness |
| Payer outputs for a transaction | outputs at the payer address | membership; the ledger revalidates the spend | Supported; construction on unverified data is issue #10 |
| Published reference scripts | outputs carrying a reference script | existence | Existence supported; non-existence unsupported (issue #39) |
| An output by reference | outputs at a transaction input | membership | Supported |
| How the registry state token was minted | mint-record of an asset | the minting transaction; supply 0 means burned | Unsupported as an answer; verified through outputs and lineage, supply from asset completeness |
| The registry's request and state history | history of an asset over a height range | complete history checked against the application root | Unsupported per item; verified by proof-free history (issues #34 and #41) |
| Whether a transaction is on chain, and how deep | inclusion | inclusion and confirmations | Unsupported in version one; settlement is issue #10 |
| The selected point and its time | tip, network-time, served-network | an accepted anchor root at the selected point; network binding | Tip unsupported always; network time unsupported in version one; network bound by the operating context; freshness from the terminal's anchor feed |
| Fees and execution budgets | protocol-parameters | the parameters in force at the selected point | Unsupported in version one; read unverified |
| Whether a script stake credential is registered | script-registered | membership in the stake state | Unsupported in version one; stake class of issue #35 |

## The seam in Haskell

`lambdasistemi/haskell-lockness` is exactly the interface Singular and cardano-keri consume: the operations as a typed interface and the codec of the data format. It consumes every provider the same way, and it replaces Singular's ledger-provider interface. Singular and cardano-keri reach the chain only through it. No Haskell enters this repository. Its acceptance is this list, checked against the operations and the data format:

- Every provider is consumed the same way, with no provider-specific code.
- Sessions are typed by the declared capability profile.
- A consumer that requires point binding or evidence the profile lacks gets a typed refusal when the session is opened, before any read.
- The codec decodes and re-encodes every valid example of the version-one corpus in `contracts/seam/v1/` and rejects every invalid one.
- Until the transport is defined, it may reach Koios in process, producing exactly the objects koios-lockness serves.

## Reconciling Singular's ledger-provider interface

Every difference between Singular's interface at revision 7d2baa053 and the seam is either adopted into the seam or is a change in Singular. The table lists each. Most differences are adopted with a new name; the Singular changes are the ones where a check moves from the provider to the consumer, where an answer's representation changes, and where the capability profile and the new operations are consumed through haskell-lockness.

| Singular | Seam | Outcome |
| --- | --- | --- |
| Chain point `Genesis` | Not in the seam: acquisition at genesis is not offered | Singular change |
| `Acquisition`, latest or at a point | The same two forms | Adopted |
| `AcquireFailure`: `WrongNetwork`, `PointNotSupported`, `AcquisitionReadFailure` | `wrong-network`, `unavailable-point`, `unavailable` | Adopted, renamed |
| `ReadFailure`: `ReleasedSession` | `session-ended`, or `unavailable-point` for a bound session | Adopted, renamed |
| `ReadFailure`: `BackendReadFailure` | `unavailable` | Adopted, renamed |
| `ReadFailure`: `MissingOutput`, `ConflictingOutput`, `NetworkTimeRefusal` | Consumer-side checks over the answer | Singular change: they leave the provider |
| `OutputQuery` | The same seven forms | Adopted |
| Reference-script empty answer, "not found by this provider" | An empty answer inside coverage is an answer; `not-covered` outside it | Singular change |
| Decoded `TxOut ConwayEra` | The output's bytes as in the creating transaction, decoded by the consumer | Singular change, inside haskell-lockness |
| `PParams` | The protocol-parameters map | Singular change in representation |
| `TipObservation` | The tip answer, never a witness | Adopted |
| `NetworkTime` interpreter | System start plus era summaries; the manifest checks stay consumer-side | Singular change in representation |
| `servedNetwork`, `scriptRegistered`, `inclusion` | The same operations | Adopted |
| `mintRecord` | The same operation, unverified in version one; verifiable through outputs and lineage | Adopted |
| `history`, a stream of blocks | An array of history blocks; paging is left to the transport | Singular change in representation |
| `HistoryFailure` checks | Consumer-side | Singular change: they leave the provider |
| `HistoricalTransaction` identifier and created outputs | Derived by the consumer from the transaction bytes, not carried | Singular change |
| `Evidenced w a` | The answer's value with an optional witness | Adopted |
| `SessionBinding` | The binding, bound or unbound | Adopted |
| The witness type parameter | The same | Adopted |
| Not in Singular: a point-binding type parameter | A second type parameter beside the witness type | Singular change |
| `submitTx`, the session tracer and the evaluation recorder | Outside the seam | Stay in Singular |
| Not in Singular: `transactions`, `lineage`, `not-covered`, the capability profile | New in the seam | Singular change: consume them through haskell-lockness |

## Items handed to the anchor shape

Issue #35 owns the anchor shape and the asset-completeness questions. The seam hands it three items, and this page does not claim that issue #35 records them.

- A per-epoch protocol-parameters commitment, so that the `protocol-parameters` evidence kind can be served.
- An era-history commitment beside it, so that the `era-history` evidence kind can be served.
- Asset-prefix completeness, which cardano-keri needs for uniqueness and absence of a checkpoint. The key layout is that of lambdasistemi/cardano-utxo-csmt#242.

## Decisions

The table records each seam decision with the alternative it rejected and the reason.

| Decision | Alternative | Why |
| --- | --- | --- |
| The seam lives in Lockness | Leave it in Singular as code | Two descriptions of one boundary drift; cardano-keri consumes the same reads |
| The operations start from Singular's shape | Design the reads afresh | The shape already ships and cardano-keri is moving onto it |
| One data format that every provider serves | A format per provider | Providers stay interchangeable and the terminal checks one set of objects |
| Layer zero is a first-class provider | Require every provider to bind points and serve evidence | Koios is useful now; its answers are honestly unverified |
| Capabilities are data and types | Run-time flags only | Code written for any provider cannot assume a snapshot or evidence, and a requirement the profile lacks fails when the session opens |
| An operation without a proof route stays in the seam, always unverified | Leave it out of the seam | Consumers need these reads, and a later proof route moves them out of the class |
| The tip is never verified; freshness comes from the anchor feed | Verify the tip through the provider | A provider can withhold newer blocks |
| Version one is the UTxO set with two trees and one combined root | One tree, or a root per tree | Both address and asset questions are answered, and the anchor signs one value per block |
| History by lineage walks, without evidence | A proof for each transaction | Hash links already prove every link; a frontier shortens the walk |
| Providers refuse in five ways; terminal outcomes stay off the wire | Providers send `no-root` and `evidence-failure` | Those outcomes come from the terminal's own roots and checks |
| An empty result inside coverage is an answer | Refuse every empty result | cardano-keri's "not registered" depends on an answer that is not a refusal |

## Limits

Not decided here: the transport, which is issue #14; the proof bytes' format, which is the index implementation's; the asset key layout, issue #35 and cardano-utxo-csmt#242; the questions about "ever", issue #44; and the evidence for protocol parameters and era history, a later version. The seam's operations have no Lean model, and no Haskell seam, provider or transport is delivered by this page.
