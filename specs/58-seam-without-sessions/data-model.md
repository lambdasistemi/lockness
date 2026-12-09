# Data model: seam format version two

Version two keeps every encoding convention of version one (closed maps with text keys, tagged arrays for choices, ledger bytes never re-encoded, deterministic examples) and every shared value (`network`, `chain-point`, `tx-input`, `output-entry`, `tx-material`, evidence objects, protocol parameters, era summaries). What changes is listed here.

## Removed

- The `acquire` operation, its `acquisition` request, the `session` record and `binding`.
- `session-id` in every answer and refusal; the `session-ended` refusal.

## Requests

Every request is a map holding `operation`, `network` and the operation's fields.

| Class | Operations | Extra request field |
| --- | --- | --- |
| State read | `outputs`, `protocol-parameters`, `network-time`, `script-registered`, `mint-record`, `history`, `inclusion` | `at`: `["point", chain-point]` or `["tip"]` |
| Archive read | `transactions`, `lineage` | none |
| Provider read | `tip`, `served-network`, `profile`, `points` | none |

The operation fields are those of version one (`query`, `script`, `asset`, `from-height`, `through-height`, `tx-ids`, `from`, `frontier`).

## Answers

Every answer is a map holding `operation`, `network`, `at` and `value`. `at` is `["point", chain-point]` for the point the provider read at, or `["tip"]` when it read at a tip it does not name. For a state read it is the point asked, or the point a tip request resolved to. For an archive read it is the provider's archive position at the time of the read. For a provider read it is the provider's tip.

- State-read answers: only `outputs`, `protocol-parameters` and `network-time` answers admit `witness`, and only when `at` names a point. History is answered up to the point and inclusion results (not found, confirmations) are relative to it.
- Archive-read answers: their point carries no witness and binds no snapshot; the client checks transaction bytes against the identifier it asked for. `transactions` answers one entry per requested identifier, in order: `["found", tx-material]` or `["not-found"]`. `lineage` answers `["walk", [* tx-material]]` (the walk back from the transaction that created `from`; the provider may stop anywhere, so the array is never a claim of completeness) or `["not-found"]` when the archive does not hold that transaction. Not found means not found as of the answer's point, never a proof of absence.
- `tip` and `served-network` answer the values of version one, without `session-id`.
- `profile` answers the capability profile: `version` 2, `binds-points`, `evidence`, `walks-lineage`, with version one's rule that a profile which does not bind points serves no evidence kind.
- `points` answers a list, possibly empty, of held points: `point` (a chain point), `since-moved` (seconds since the cursor holding it last moved or jumped) and `next-move` with `blocks` (exact number of blocks until that cursor next moves) and `seconds` (an estimate at about 20 seconds per block). Cursors that advance every block, the tip and the stable point, have `next-move.blocks` = 1. The size of a jump is not reported.

## Refusals

| Refusal | Fields | When |
| --- | --- | --- |
| `unavailable-point` | `network`, `point` | A state read at a point the provider does not hold, or one finishing after its point retired. |
| `wrong-network` | `asked`, `served` | A request naming a network the provider does not serve. |
| `not-covered` | `operation` | An operation outside the provider's declared coverage (any of the thirteen). |
| `unavailable` | `reason` | The provider cannot answer now. |

A read at the tip is never refused `unavailable-point`. `no-root` and `evidence-failure` remain terminal outcomes, never sent.

## What the format cannot say

- An answer's `network` matches its request, and a state-read answer's `at` is the point asked (any point, or the unnamed tip, for a tip read).
- A provider whose profile does not bind points answers every read with `["tip"]`, and `points` with an empty list.
- The order and count rules of version one (one `inclusion` and `transactions` entry per identifier, in order) and its unit-interval and evidence-list rules.
