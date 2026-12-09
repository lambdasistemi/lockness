# Contract registry — milestone 4

contract:  version-one CDDL objects and example corpus
parties:   lockness (defines), haskell-lockness (decodes and re-encodes), koios-lockness and lockness-ledgers (serve, later)
invariant: every consumer and provider decodes and re-encodes the same corpus byte for byte and rejects the negative examples
enforced:  PARTIAL — lockness tools/check-cddl.sh validates every example and fails closed on schema augmentation (33a372b); haskell-lockness codec tests at that pin in progress; two coverage gaps (later evidence kinds in profiles, asset witnesses) being added. Was: NONE, to become the haskell-lockness test suite reading the corpus at a pinned lockness revision; the design lane adds a CDDL validation check in lockness

contract:  combined root of the two trees
parties:   lockness Lean model (states it), cardano-utxo-csmt (computes the trees), lockness-ledgers (measures it), future anchor (signs it)
invariant: one value per block, the hash of the address-tree root and the asset-tree root, both trees ending at the hash of one stored output
enforced:  NONE — the model lane proves membership against it; nothing yet checks that cardano-utxo-csmt can produce it

contract:  asset key layout
parties:   cardano-utxo-csmt #242 (builds), lockness #43 (defines), lockness-ledgers (measures leaf counts)
invariant: policy id prefix, then raw asset name, then output reference; only outputs carrying native assets; one leaf per output and asset
enforced:  NONE until #242 fixtures land; then enforced inside cardano-utxo-csmt only. Layout decided: policy id (28) || name length (1) || name || stored-output key; prefix equals cardano-node-clients AssetKey prefix (ce16b6d), tail differs

contract:  address tree unchanged by the asset index
parties:   cardano-utxo-csmt #242, every current consumer of address roots and proofs
invariant: same UTxO set gives the same address keys, roots and proofs
enforced:  required by #242 as golden controls; NONE until that PR lands

contract:  Singular's ledger-provider interface and the seam operations
parties:   lockness #43 (seam), lambdasistemi/singular (Singular.Registry.LedgerProvider), haskell-lockness (replaces it)
invariant: every difference adopted into the seam or named as a Singular change
enforced:  NONE — the design page records the reconciliation; no check

contract:  Koios layer zero produces exactly the Lockness objects
parties:   haskell-lockness in-process Koios backend, koios-lockness (not in this milestone)
invariant: refuses a named point, unbound sessions, no witness, same objects as the corpus
enforced:  NONE for koios-lockness (waived: not in this milestone); the haskell-lockness backend is tested against the corpus
