# Data

- GraphWalk: visited (checked ids the walk entered), reached (frontier ids the walk met and did not enter).
- Frontier: the terminal's list of verified transaction ids.
- Cache entry: a frontier id with the state derived behind it; in the statements the state is the set of
  ids behind the item (its walk to the mints), so equality with the walk to the mints is checkable.
- Certain item: an id whose block point sits more than k positions below the tip of the canonical branch
  at selection, k the security parameter (a variable).
- Probable item: any other cached id. Used only when the current walk reaches it.
- Premise: TxHashBinding (from Lineage). Rollback, Extends and canonical are inherited from Chain.
