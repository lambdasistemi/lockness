# The chain-reading seam

As an application developer (Singular, cardano-keri), I write my chain reads once against the seam's operations. I ask each state read at a chain point I name, or at the tip when my provider cannot name points, and every answer tells me the point it was read at. I choose the provider: koios-lockness, whose answers stay unverified, or a Lockness ledger provider, whose answers are checked against an anchor root I accept. I open, keep and lose nothing between two reads. My application code does not change, and no answer is ever reported as verified without its evidence.

As a provider or seam implementer, I read the same page and learn what my implementation must accept: the capability profile I publish, the points I hold and report, the reads I serve at them, the data format I serve and the acceptance of the seam in Haskell.

## Who reads through the seam

Singular and cardano-keri read the chain only through the seam, in its Haskell form, the repository `lambdasistemi/haskell-lockness`. Providers serve the Lockness data format: `lambdasistemi/koios-lockness` is the first, a layer-zero provider over Koios; a Lockness ledger provider follows, with evidence; any third party can serve the same format, so providers are interchangeable. The seam's operations and its data format are Lockness contracts, written in the [CDDL of version two](https://github.com/lambdasistemi/lockness/blob/main/contracts/seam/v2/seam.cddl), with an example corpus (issues #46 and #58). Version one, which had sessions, stays beside it unchanged. How a consumer sends an operation to a provider is the transport, which is deferred to issue #14: until it is defined, the shared types are the contract. Verification depends only on the data and its evidence, never on the transport.

<!-- diagram: seam -->
<div class="diagram"><a href="../diagrams/seam.png?v=6acff3494aa55f19"><img src="../diagrams/seam.png?v=6acff3494aa55f19" alt="Applications reach providers through the seam in Haskell; providers answer in the Lockness data format; the terminal combines each answer with roots from anchors and classifies it as verified, unverified or refused." width="444" loading="lazy"></a></div>
<p class="diagram-links"><a href="../diagrams/seam.png?v=6acff3494aa55f19">Open full size</a> · <a href="../diagrams/seam.mmd?v=3830048ebf3a685e">Mermaid source</a></p>

The diagram reads from the application down to the answer's classification. The application asks for operations through haskell-lockness, which sends requests in the data format to the provider the application chose. Every request names its network, and a read of state names a chain point or the tip. The provider answers, with evidence where the operation admits it and the answer is bound to a named point, or refuses. Every answer to a read of state says the point it was read at. The terminal combines the answer with the roots and the freshness feed of its own anchors, then classifies the answer as verified, unverified or refused. The provider never sees a verdict, and the verdict is never part of the data.

Singular's own ledger-provider interface is where the seam starts: its operations and the shapes of their answers. Lockness takes them, gives them one data format and one set of rules, and designs the proofs behind them. Where that interface acquires a session at one point and then reads within it, the seam names the point in each state read instead, and every answer states the point it was read at. Two descriptions of one boundary would drift; this page is the description.

## Reads, points and the capability profile

Providers differ in two capabilities: naming chain points, which is serving reads at points they hold, and serving evidence, of which kinds. A provider publishes them as its capability profile, which is an ordinary query (`profile`): whether it binds points (`binds-points`), which evidence kinds it serves (`evidence`), and whether a lineage answer may go beyond the first link (`walks-lineage`). A profile that does not bind points serves no evidence kind. The profile is data in the data format and a type in the Haskell seam.

- **In the data format** it is data: the profile the provider answers with, the points it reports holding (`points`), the network and point each answer states, and an optional witness on the answers that admit one.
- **In the Haskell seam** it is a type. A provider is typed by the profile it publishes, so code written for any provider cannot assume points or evidence. A consumer that requires either reads the profile before any other read and refuses a provider whose profile lacks it. Singular's interface already does this for evidence, with a witness type parameter whose Koios instance is the empty type; point binding becomes a type parameter beside the witness type.
- **Data-dependent availability** stays a run-time answer or an explicit refusal: which points a provider holds, what its coverage includes. A type cannot say these, because they change while the application runs.

A read names what it reads at. Every request names its network. A read of state also names a chain point, or the tip for a provider that cannot name points; the seven state reads are the outputs, the protocol parameters, the network time, whether a script is registered, the mint record of an asset, an asset's history and the inclusion of transactions. The answer states the network and the point it was read at, or that the read was at a tip the provider does not name. A terminal therefore checks an answer under the root it accepted for the point the answer states, whatever reads came before it. The rules for choosing and keeping points are those of [chainpoint reads](chainpoints.md). A read at a point the provider does not hold, or one that finishes after its point retired, is refused `unavailable-point` and carries the network and the point; the provider never answers from another point, and the client asks again at a point the provider holds. A read at the tip is never refused for its point. Nothing is opened before a read and nothing is released after it.

The reads by transaction identifier, `transactions` and `lineage`, name no point in the request: they read the transaction archive, which is content-addressed, not a snapshot. Their answers state the provider's archive position at the time of the read, which binds no snapshot and carries no witness, and an identifier the archive does not hold is answered "not found" as of that point, never refused and never a proof of absence. The reads of the provider itself, `tip`, `served-network`, `profile` and `points`, name no point either, and their answers state the provider's tip. The `points` read lists each point the provider holds with the seconds since the cursor holding it last moved or jumped, and when that cursor next moves: the number of blocks exactly, and the seconds as an estimate at about twenty seconds per block. A cursor that advances every block, the tip and the stable point, has one block to its next move. The size of a jump is not reported. Which points a ledger provider retains and how its cursors move are decided with the provider, not here; the seam fixes only how held points are reported.

## The operations

An application has thirteen things it can ask, all reads, in three classes. The state reads name a point or the tip: outputs by query, protocol parameters, network time, whether a script is registered, the mint record of an asset, an asset's history over a height range, and the inclusion of named transactions. The archive reads name no point: transactions by identifier, and the lineage of an output. The provider reads name no point either: the tip, the network the provider serves, the capability profile, and the points the provider holds. Every request also names its network.

The outputs operation takes one of seven query forms: outputs at an address, holding an asset, holding any asset of a policy, at a transaction input, carrying a reference script, and a union (any-of) or an intersection (all-of) of other queries.

Every answer is a map holding `operation`, `network`, `at` and the `value`, and, only where the operation admits one, a `witness`. `at` is the point the provider read at, or the tip when it read at a tip it does not name: for a state read the point asked, or the point a tip request resolved to; for an archive read the provider's archive position at the time of the read; for a provider read the provider's tip. A witness is a non-empty array of evidence objects, and the key is absent when an answer carries none. Three operations admit a witness: `outputs`, with the four tree evidence kinds; `protocol-parameters` and `network-time`, whose kinds the format defines and no provider serves yet. A witness appears only on a state-read answer that names its point: the format rejects one on an answer whose point is the tip, which is the answer of a provider that cannot name its tip. A request made at the tip may be answered at a point the provider names, and that answer may carry a witness. Every other answer has no `witness` key at all, and the format rejects one that has it. The next table gives each operation's inputs besides its network, the value of its answer, and whether it admits a witness.

| Operation | Inputs | Value of the answer | Witness |
| --- | --- | --- | --- |
| outputs | a point or the tip; an output query | output entries, each a transaction input and the output's exact bytes; possibly none | tree evidence at a named point, one object per proof: address membership or completeness, asset membership or completeness |
| protocol-parameters | a point or the tip | the Conway protocol parameters, every one present | kind `protocol-parameters` at a named point, encodable and served by no provider yet |
| tip | none | slot, block hash, height and block time | never |
| network-time | a point or the tip | the system start and a non-empty list of era summaries | kind `era-history` at a named point, encodable and served by no provider yet |
| script-registered | a point or the tip; a script hash | true or false | none |
| mint-record | a point or the tip; an asset | nothing, or the minting transaction, the inputs it spent and the current supply | none |
| history | a point or the tip; an asset; optional first and last height | blocks up to the point, each with its height, its chain point and non-empty transactions; each transaction carries its body, witness set, optional auxiliary data and validity flag, with the outputs it spends and the outputs it references resolved | none |
| inclusion | a point or the tip; a non-empty list of transaction identifiers | one result per identifier, in the order asked, relative to the point: included, with a chain point and confirmations, or not found | none |
| transactions | a non-empty list of transaction identifiers | one entry per identifier, in the order asked: found, with the transaction as its block holds it (body, witness set, optional auxiliary data and validity flag), or not found | none |
| lineage | an output; the frontier of transaction identifiers the consumer already holds | a walk: the transactions going back from the one that created the output, possibly none; or not found when the archive does not hold that transaction | none |
| served-network | none | the network | none |
| profile | none | the capability profile: version 2, whether points are bound, the evidence kinds served, whether a lineage walk goes beyond the first link | none |
| points | none | each held point with the seconds since its cursor last moved or jumped and its next move, exact in blocks and estimated in seconds; possibly none | none |

Besides the refusals every read can receive, listed in the next section, a state read is refused `unavailable-point` when its point is not held. An identifier the archive does not hold is not a refusal: `transactions` answers it not found in its place, so the answer has no gap, and `lineage` answers not found when the archive does not hold the transaction that created the output.

The terminal classifies an answer as verified, unverified or refused, as the [verdict layer](../model/index.md#classify-verdicts) defines. The verdict is never part of the data. Answers to state reads state their point, so the terminal can check them under the root it accepted for that point, and the [operating context](../model/index.md#bind-the-operating-context) binds the network. Submitting a transaction stays outside the seam: it is not a read.

## Provider refusals

A provider refuses in four ways, and only these four. A refusal answers a request instead of an answer.

| Refusal | Required fields | When it applies |
| --- | --- | --- |
| `unavailable-point` | `network`, `point` | A state read at a point the provider does not hold, or one that finishes after its point retired. The point is the one asked. A read at the tip is never refused for its point. |
| `wrong-network` | `asked`, `served` | A request naming a network the provider does not serve. |
| `not-covered` | `operation` | An operation, any of the thirteen, whose answer the provider's declared coverage does not include. |
| `unavailable` | `reason` | The provider cannot answer now. This is availability, never evidence. |

A provider that cannot cover a query refuses it `not-covered`. It never answers an empty list for a query it cannot cover. An empty result inside the provider's coverage is an answer, and whether it proves absence is the terminal's classification from the evidence, which is none for a layer-zero provider. This matters to cardano-keri: its "not registered" answer depends on an empty result that is an answer and not a refusal in disguise.

Two outcomes are not refusals of a provider. `no-root` and `evidence-failure` are outcomes the terminal computes, from the roots it accepted and the evidence it checked; no provider sends them. Issue #12's refusal map is recorded as the terminal's outcome set, not as something a provider sends.

## The layer-zero provider

Koios cannot name a point: every read answers at whatever tip Koios has, so several reads may see different tips. It returns no evidence. It is still a valid, first-class provider, and the seam expresses it honestly. Its profile has `binds-points` false and no evidence kinds, and its `points` answer is empty. It refuses a read at a named point `unavailable-point`, since it holds none, answers every state read at the tip, and no answer has a witness. The terminal classifies what it reads from a layer-zero provider as unverified. The model proves this as `unbound_only_unverified` ([verdict section](../model/index.md#classify-verdicts)), stated there for an offer declared unbound at the selected point, inside the operating context: the classification is unverified and acceptance never succeeds, for the reason that the offer is unbound when a verifier is configured and that no verifier is configured otherwise. With a verifier configured, a selection on another network is refused before any read. Stating this for a read at the tip is part of the model change of issue #58.

`lambdasistemi/koios-lockness` is that provider: it reads Koios and serves Lockness answers in the data format. Singular's Koios provider already behaves this way at revision 7d2baa05.

## Reading at the tip several times

Each read at the tip of a provider that names no point is a separate unverified observation at a point the provider does not name. No two reads are known to be at the same point or in order, so nothing follows from combining them that does not follow from each alone, and an absence in one read does not contradict a presence in another. For cardano-keri, a burned checkpoint must not reappear as live because two reads saw different tips.

An application keeps its own model's permanent facts. A fact its model makes irreversible stays established once observed. In cardano-keri's registry a checkpoint that reached its terminal state is permanent: Singular's model proves it as `step_preserves_terminal`. A later read that shows the checkpoint live is not a revival. From that disagreement the application infers neither a revival, nor which read is newer, nor on which branch either was made: the read may come from another branch, or may be wrong. That conclusion is never verified in version one, because it rests on unverified reads.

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

Each provider chooses which points it holds and reports them with the `points` read: every block of its fork, or samples. The terminal picks a point its anchors endorsed and the provider holds.

## History without evidence: lineage walks

Every historical fact Singular and cardano-keri read is reached by walking a lineage back from an output proven live at the selected point. A transaction identifier is the hash of its body, and a body names its inputs by identifier. A valid transaction spends its ordinary inputs, so a valid transaction that took effect proves they existed. For a token minted once in quantity one, the lineage from the live output to the mint is complete by construction.

The identifier authenticates the body and nothing else. The validity flag is served beside the body and is not covered by the hash, so a body that matches its identifier says nothing about whether the transaction took effect. What establishes the branch is the index of the output the walk reached, an output proven live at the selected point or spent by a later transaction in the walk. An output at an index below the body's output count exists only if the transaction was valid: the walk follows its ordinary inputs, and the served validity flag must be true. An output at the collateral-return index, equal to the body's output count, exists only if the transaction was invalid: the transaction consumed its collateral inputs and created the return, leaving its ordinary inputs unspent, so the walk follows its collateral inputs, and the served flag must be false. Any other case is outside the proof route. A served flag that disagrees with the branch the index decides is refused as material, never trusted. The flag is never evidence by itself.

The `transactions` and `lineage` operations therefore serve plain material, with no evidence and never a completeness claim. The provider serves transactions by identifier and may keep its own unproven indexes, from transaction to block, from asset to the transactions that moved it, and from output to the transaction that spent it, so that it can answer a whole lineage in one round trip. It may stop anywhere, and the client continues with `transactions`. The profile's `walks-lineage` tells a consumer before reading whether one round trip can serve a lineage.

A client that keeps a frontier of transaction ids follows the rule of issue #41. Walking back by hash links from an output proven live at the selected point, it stops on each path only when it reaches an item of its frontier or a mint; a path that reaches neither continues. A provider's statement that the client is up to date proves nothing. A frontier item deeper than the security parameter is certain and never invalidated by a rollback. An application may also keep items inside the rollback window as a probable cache. If the walk from the new point reaches a probable item, the item is confirmed on the current branch and the walk may stop there. If the walk passes below it without meeting it, the item and all state derived from it are dropped. Correctness never depends on the probable cache: a miss only lengthens the walk. The frontier form of issue #41 is pending design work and has no theorem yet.

Uniqueness holds for cardano-keri. Every lineage cardano-keri walks starts at a single mint of quantity one, checked in the Singular model it pins at revision d69ab005. A key moves only from unknown to active to terminal (`refusal` in `lean/Singular/Model/Fold.lean`). Terminal is permanent (`step_preserves_terminal`). At most one active token exists per key (`Consistent`). The registry state token is named from a seed input its minting transaction spends. A different registry is a different policy, so a separate lineage.

Questions about "ever" are left out: whether an asset was ever minted, every transfer ever made, whether a name is fresh. None of them is answered by state at a point or by lineage walks, and version one does not serve them; they are deferred to issue #44.

## The transaction archive

The largest store is the provider's archive of transactions, served by identifier for lineage walks. It needs no proofs: the client checks each body against its identifier and each link against the inputs the body names, and takes the branch of each link, ordinary inputs or collateral inputs, from the index of the output the walk reached. It is immutable once deeper than the security parameter, so it is content-addressed, cacheable and shareable between providers. A provider may serve it as an index over its own node's blocks, from transaction identifier to block point, instead of a second copy, or keep a copy filtered by policy or address and advertise that coverage.

Transactions are stored as they appear in blocks: redeemers sit in the witness set, committed by the body's script-data hash, and the validity flag is the block's. Coverage is declared. A transaction the archive does not hold, whether it lies outside the declared coverage or is unknown, is answered not found; it is never a refusal, never a gap in the answer and never a proof of absence.

## What a light client costs

A client that reads only current state needs one proof per query at the selected point and keeps nothing. A client that reads history keeps a frontier of transaction ids. On each query it walks every path back from the output proven live at the selected point until the path reaches a frontier item or a mint, so the links it covers are those newer than the frontier items its paths reach, and a path that misses its frontier only lengthens the walk. With a certain frontier deeper than the security parameter, that is the application's own activity inside the rollback window. A client that also keeps probable items drops an item, and all state derived from it, when a new walk passes below it without reaching it; without that bookkeeping, the walk covers the links of the last security-parameter blocks on every query. Its cold start walks the whole lineage once.

## Mapping to the capability list

Each operation maps to the capability list as supported or unsupported. A supported row names what the Lean model proves, with its premises, only where a theorem states that very claim; otherwise the row names a proposed proof route and no theorem, because the model does not yet cover that wire operation. An unsupported row gives the reason and what a consumer does instead: read the answer unverified, or refuse. Outputs split by query form and by guarantee: membership, completeness, uniqueness and absence. The first table covers every operation; the second covers the reads cardano-keri needs. Theorem names refer to [the model](../model/index.md).

| Read | Status | What the model proves | Proposed route, reason, or what a consumer does |
| --- | --- | --- | --- |
| Outputs at an address, membership | Supported by a proposed route | No theorem states it for this operation; `verifyLedger_sound` concerns the policy's unique state output and its datum root | Membership proof in the address tree under the combined root |
| Outputs at an address, completeness | Supported | `accept_entries_sound`: an accepted all-entries claim lists exactly the entries under the requested prefix, under an honest accepted root, faithful encoding, `CompletenessSound` and a key layout in which the prefix matches the query, which the address layout of cardano-utxo-csmt gives | Address prefix in the address tree |
| Outputs holding an asset or a policy, membership | Supported by a proposed route | No theorem states it for this operation | Membership proof in the asset tree under the combined root |
| Outputs holding an asset, uniqueness and absence | Supported once the asset key layout is fixed | `verifyLedger_required_complete_sound`: after the state output carrying the policy's asset verifies, it is the only output carrying it, under `CompletenessSound`, `AssetKeyLayout`, faithful encoding, sound observations and an honest accepted root. `accept_entries_sound` on the asset prefix lists exactly the entries under it, and absence is an empty listing under a layout in which the prefix matches the query, never a failed lookup | The layout is an item for issue #35 and lambdasistemi/cardano-utxo-csmt#242; until then the consumer reads the answer unverified |
| Outputs holding any asset of a policy, completeness | Supported once the asset key layout is fixed | `accept_entries_sound` on the policy prefix, under the same premises. A policy listing can hold several assets in several outputs, so it does not prove a unique output | Policy prefix in the asset tree |
| Outputs at a transaction input | Supported by a proposed route | No theorem states it | Membership in the address tree; the terminal checks the input in the key |
| Outputs carrying a reference script, existence | Supported by a proposed route | No theorem states it | Membership proof, and the terminal checks the script hash |
| Outputs carrying a reference script, non-existence | Unsupported | None | Issue #39; the consumer treats an empty answer as not found by this provider |
| Any-of and all-of | As their members | As their members | A union or an intersection is complete only if every member is |
| protocol-parameters, network-time | Unsupported in version one | None | No anchored commitment yet; the consumer reads them unverified, since a wrong value only makes the ledger reject the transaction (construction on unverified data, issue #10); later supported by the per-epoch commitments, an item for issue #35 |
| tip | Unsupported always | None | No route proves a point is the latest; freshness comes from the anchor feed |
| served-network | Unsupported as a provider claim | `out_of_context_refused`: out of context, acceptance refuses before reading the provider | The terminal's operating context binds the network (issue #30) |
| script-registered | Unsupported in version one | None | The stake class of issue #35, lambdasistemi/cardano-stake-csmt; the consumer reads it unverified |
| mint-record | Unsupported as an answer | None for the answer | Proposed route: outputs holding the asset with asset evidence, then the lineage to the mint; supply from asset completeness, once its layout is fixed |
| history | Unsupported per item | `accept_history_state_sound`: the reconstructed state is the honest state under its premises, and nothing is concluded about the transaction list. Exactly the honest relevant transactions need `accept_history_sequence_sound` and its history-commitment premise | Proof-free history against the application root (issue #34); the suffix and frontier form of issue #41 is pending and is not evidence |
| inclusion | Unsupported in version one | None | No transaction tree. A transaction whose created output is proven live is included at or before the selected point; confirmations stay unverified; settlement is the terminal's own observation (issue #10) |
| transactions, lineage | No evidence needed | None | Each body is checked against its identifier, the hash of the body, and each link against the inputs the body names, under hash collision resistance. Which inputs a link follows is decided by the index of the reached output: below the body's output count, the ordinary inputs and a valid flag; at the collateral-return index, the collateral inputs and an invalid flag; any other case is outside the proof route. A disagreeing flag is refused, never trusted |

### Reads cardano-keri needs

The registry reads one checkpoint per identifier, the list of live checkpoints and the endpoint board, payers' outputs, outputs by reference, published reference scripts, how its state token was minted, its request and state history, the inclusion of a transaction, the selected point and its time, fees, and whether a script credential is registered. The table says which of these Lockness supports, and by which route.

| What cardano-keri reads | Operation | Guarantee needed | Status |
| --- | --- | --- | --- |
| The checkpoint of one identifier | outputs holding the checkpoint asset | membership; uniqueness; absence, to report "not registered" | Membership by a proposed route; `verifyLedger_sound` proves the policy's unique state output under the one-shot and witness premises. Uniqueness and absence by `verifyLedger_required_complete_sound` and `accept_entries_sound`, once the asset key layout is fixed (issue #35, cardano-utxo-csmt#242); until then read unverified |
| The list of live checkpoints | outputs at the checkpoint address | completeness of the address set | Supported: `accept_entries_sound` on the address prefix |
| The endpoint board | outputs at the board marker address | completeness, since a hidden entry changes the watchability grade | Supported: `accept_entries_sound` on the address prefix |
| Payer outputs for a transaction | outputs at the payer address | membership; the ledger revalidates the spend | Proposed route; construction on unverified data is issue #10 |
| Published reference scripts | outputs carrying a reference script | existence | Existence by a proposed route; non-existence unsupported (issue #39) |
| An output by reference | outputs at a transaction input | membership | Proposed route |
| How the registry state token was minted | mint-record of an asset | the minting transaction; supply 0 means burned | Unsupported as an answer; proposed route through outputs and lineage, supply from asset completeness |
| The registry's request and state history | history of an asset over a height range | complete history checked against the application root | Unsupported per item; the reconstructed state by `accept_history_state_sound`, the exact transactions only under `accept_history_sequence_sound` and its commitment premise; the frontier form of issue #41 is pending |
| Whether a transaction is on chain, and how deep | inclusion | inclusion and confirmations | Unsupported in version one; settlement is issue #10 |
| The selected point and its time | tip, network-time, served-network | an accepted anchor root at the selected point; network binding | Tip unsupported always; network time unsupported in version one; network bound by the operating context; freshness from the terminal's anchor feed |
| Fees and execution budgets | protocol-parameters | the parameters in force at the selected point | Unsupported in version one; read unverified |
| Whether a script stake credential is registered | script-registered | membership in the stake state | Unsupported in version one; stake class of issue #35 |

## The seam in Haskell

`lambdasistemi/haskell-lockness` is exactly the interface Singular and cardano-keri consume: the operations as a typed interface and the codec of the data format. It consumes every provider the same way, and it replaces Singular's ledger-provider interface. Singular and cardano-keri reach the chain only through it. No Haskell enters this repository. Its acceptance is this list, checked against the operations and the data format:

- Every provider is consumed the same way, with no provider-specific code.
- Providers are typed by the capability profile they publish.
- A consumer that requires point binding or evidence the profile lacks refuses the provider after reading its profile, before any other read.
- The codec decodes and re-encodes every valid example of the version-two corpus in `contracts/seam/v2/` and rejects every invalid one.
- Until the transport is defined, it may reach Koios in process, producing exactly the objects koios-lockness serves.

## Reconciling Singular's ledger-provider interface

Every difference between Singular's interface at revision 7d2baa053 and the seam is either adopted into the seam or is a change in Singular. The table lists each. Most differences are adopted with a new name; the Singular changes are the ones where a check moves from the provider to the consumer, where an answer's representation changes, and where the capability profile and the new operations are consumed through haskell-lockness.

| Singular | Seam | Outcome |
| --- | --- | --- |
| Chain point `Genesis` | Not in the seam: a read at genesis is not offered | Singular change |
| `Acquisition`, latest or at a point | Not in the seam: each state read names a point, or the tip | Singular change |
| `AcquireFailure`: `WrongNetwork`, `PointNotSupported`, `AcquisitionReadFailure` | `wrong-network`, `unavailable-point`, `unavailable`, on any read | Adopted, renamed |
| `ReadFailure`: `ReleasedSession` | Not in the seam: there is no session to release; a read at a point no longer held is `unavailable-point` | Singular change |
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
| `HistoryBlock`, which holds a height and its transactions | A block also carries its chain point; a height cannot recover the block hash across forks | Singular change: the point is new |
| `HistoryFailure` checks | Consumer-side | Singular change: they leave the provider |
| `HistoricalTransaction` identifier and created outputs | Derived by the consumer from the transaction bytes, not carried | Singular change |
| `historicalCbor` and `historicalTx`, the standalone transaction | The block's own components as byte strings: body, witness set, optional auxiliary data, and one validity flag. Wrapping the standalone transaction encoding does not satisfy the format | Singular change |
| `Evidenced w a` | The answer's value with an optional witness | Adopted |
| `SessionBinding` | Not in the seam: the answer states its point, or that it was read at the tip | Singular change |
| The witness type parameter | The same | Adopted |
| Not in Singular: a point-binding type parameter | A second type parameter beside the witness type | Singular change |
| `submitTx`, the session tracer and the evaluation recorder | Outside the seam | Stay in Singular |
| Not in Singular: `transactions`, `lineage`, `not-covered`, the capability profile and the held points as queries | New in the seam | Singular change: consume them through haskell-lockness |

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
| Capabilities are data and types, and the profile is a query | Run-time flags only | Code written for any provider cannot assume a snapshot or evidence, and a requirement the profile lacks fails when the profile is read, before any other read |
| Every read names its network and, for state, its point; there are no sessions | Open a session at a point, then read inside it | A session is state both sides must keep, lose and recover; a point named in each state read makes each read stand alone, and every answer states the point it was read at |
| The archive reads name no point and answer not found when the archive lacks a transaction | Bind the lineage walk to the snapshot, or refuse an identifier the archive does not hold | The archive is content-addressed, so a point adds nothing; not found is an answer and never a proof of absence |
| A provider reports the points it holds and when each next moves, as a query | Leave held points to the transport or to documentation | A client that must ask again at a held point needs to know which points they are |
| An operation without a proof route stays in the seam, always unverified | Leave it out of the seam | Consumers need these reads, and a later proof route moves them out of the class |
| The tip is never verified; freshness comes from the anchor feed | Verify the tip through the provider | A provider can withhold newer blocks |
| Version one is the UTxO set with two trees and one combined root | One tree, or a root per tree | Both address and asset questions are answered, and the anchor signs one value per block |
| History by lineage walks, without evidence | A proof for each transaction | Hash links authenticate each body, and the index of the reached output decides whether the walk follows ordinary or collateral inputs, which the served validity flag cannot; a frontier shortens the walk |
| Providers refuse in four ways; terminal outcomes stay off the wire | Providers send `no-root` and `evidence-failure` | Those outcomes come from the terminal's own roots and checks |
| An empty result inside coverage is an answer | Refuse every empty result | cardano-keri's "not registered" depends on an answer that is not a refusal |

## Limits

Not decided here: the transport, which is issue #14; the proof bytes' format, which is the index implementation's; the asset key layout, issue #35 and cardano-utxo-csmt#242; the questions about "ever", issue #44; and the evidence for protocol parameters and era history, a later version. The seam's operations have no Lean model, and no Haskell seam, provider or transport is delivered by this page.
