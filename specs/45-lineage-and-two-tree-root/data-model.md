# Data

## Two-tree root

- Tree: address or asset.
- TwoTreeScheme: combine (two tree roots to the signed root), outputHash (stored output bytes to
  leaf value), checkLeaf (witness, tree root, index key, leaf value to Bool). Abstract; no layout.
- MemberAnswer: point, addressRoot, assetRoot, output bytes, witness. Every field is provider data.
- MemberClaim: point, accepted combined root, tree, key, decoded entry.
- Honest parameters: honestTreeRoot per point and tree; honestLeaf relation per point, tree, key,
  value; layouts: one KeyLayout per tree.
- Premises (Prop definitions): CombinedRootHonest, CombineBinding (equal combinations have equal
  address roots and equal asset roots), LeafSound, TreesEndAtStore (an honest leaf's value is the
  output hash of the object bytes of an entry in the ledger stored under that key in that tree's
  layout), OutputHashBinding (injective). Inherited: HonestRootCorrespondence, ObjectEncodingFaithful.

## Lineage

- OutRef: transaction id bytes and output index.
- TxBody: inputs (OutRef list), outputs (TxOut list), whether it mints the token.
- ServedTx: body bytes and validity flag, as the provider serves them by id.
- Archive: transaction id to optional ServedTx; an arbitrary function.
- LineageScheme: txHash (body bytes to id), decodeBody, decodeRef (TxIn to OutRef), carries (TxOut
  carries the token).
- Honest parameters: the valid honest transactions up to the selected point, as body bytes in chain
  order.
- Premises: TxHashBinding (injective on bodies), InputsEarlier, SpentOnce, TokenConserved, MintedOnce
  (once, quantity one), and the live output: produced by an honest transaction, spent by none.
