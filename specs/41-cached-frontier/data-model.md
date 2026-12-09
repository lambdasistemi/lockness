# Data

- GraphWalk: visited (checked ids the walk entered), reached (frontier ids the walk met and did not enter).
- Frontier: the terminal's list of verified transaction ids.
- Cache entry: a frontier id with the state derived behind it; in the statements the state is the set of
  ids behind the item (its walk to the mints), so equality with the walk to the mints is checkable.
- Certain item: an id whose block point sits more than k positions below the tip of the canonical branch
  at selection, k the security parameter (a variable).
- Probable item: any other cached id. Used only when the current walk reaches it.
- Premise: TxHashBinding (from Lineage). Rollback, Extends and canonical are inherited from Chain.

## Suffix history

- SuffixAnswer: the id of the start item the terminal named, and the transactions after it in the
  provider's order. Beside the inherited history answer; no inherited type changes.
- Kept item: an item id, the relevant history accepted up to it, and the state reached there.
- Hash-chain links: an item's id, its predecessor's id (none for the first relevant item), and the id of
  the last item a state commits to.
- Inclusion check: the provider's claim that an item is on the chain at the selected point, checked
  against the root accepted there; its soundness is a premise.

## Anchor windows

- Anchor window: a trusted anchor's key and the points it publishes on its current fork, oldest first.
  Taken as input by each command; nothing is carried between commands.
- Endorsers of a point: the trusted keys whose windows contain it, without duplicates.
- Chain view: the points whose endorsers form a set the agreement policy accepts.
- Selected point: the point of the view with the greatest slot; none when the view is empty or two
  distinct points share the greatest slot.
