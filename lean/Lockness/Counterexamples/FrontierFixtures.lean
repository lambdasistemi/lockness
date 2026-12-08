import Lockness.Frontier
import Lockness.Counterexamples.AppFixtures

namespace Lockness.Counterexamples.FrontierExamples
open AppExamples

-- Fixture encodings, not proposed ones: a transaction's bytes are one byte, its id is that byte
-- behind 170, an output that carries the token is [1] and any other output is [0].
def plain : TxOut := [0]
def token : TxOut := [1]
def idOf (n : UInt8) : Bytes := [170, n]
def ref (n : UInt8) (k : Nat) : OutRef := ⟨idOf n, k⟩

-- A funding transaction; the mint, which splits the token into two outputs; a left and a right
-- transfer, the right one with two carrying outputs; a merge of both transfers that also spends a
-- funding output; two live transfers, one from the merge and one from the right transfer's second
-- output; a transfer the rolled-back branch had, spending the same left output as the merge; a
-- transaction that is valid on one branch and invalid on the other, creating the token both as an
-- ordinary output and as its collateral return; and a forged mint.
def fundingBody : TxBody := ⟨[], [plain, plain], false, [], none⟩
def mintBody : TxBody := ⟨[ref 0 0], [token, token], true, [], none⟩
def leftBody : TxBody := ⟨[ref 1 0], [token], false, [], none⟩
def rightBody : TxBody := ⟨[ref 1 1], [token, token], false, [], none⟩
def mergeBody : TxBody := ⟨[ref 2 0, ref 3 0, ref 0 1], [token], false, [], none⟩
def firstLiveBody : TxBody := ⟨[ref 4 0], [token], false, [], none⟩
def secondLiveBody : TxBody := ⟨[ref 3 1], [token], false, [], none⟩
def abandonedBody : TxBody := ⟨[ref 2 0], [token], false, [], none⟩
def twoBranchBody : TxBody := ⟨[ref 3 1], [token], false, [ref 2 0], some token⟩
def forgedMintBody : TxBody := ⟨[], [token], true, [], none⟩

def bodies : List (Bytes × TxBody) :=
  [([0], fundingBody), ([1], mintBody), ([2], leftBody), ([3], rightBody), ([4], mergeBody),
   ([5], firstLiveBody), ([6], secondLiveBody), ([7], abandonedBody), ([8], twoBranchBody),
   ([9], forgedMintBody)]

def scheme : LineageScheme :=
  ⟨fun bytes => 170 :: bytes,
   fun bytes => (bodies.find? fun entry => decide (entry.1 = bytes)).map fun entry => entry.2,
   fun output => decide (output = token)⟩

-- The honest chain at the selected point, with the ledger's flags, and the chain the session that
-- built the cache saw: the branch that was rolled back, on which the merge never happened and the
-- two-branch transaction was invalid.
def honest : List (Bytes × Bool) :=
  [([0], true), ([1], true), ([2], true), ([3], true), ([4], true), ([5], true), ([6], true),
   ([8], true)]
def earlier : List (Bytes × Bool) :=
  [([0], true), ([1], true), ([2], true), ([3], true), ([4], true), ([7], true), ([8], false)]

-- A provider serving every transaction of a chain with the ledger's flag.
def archiveOf (chain : List (Bytes × Bool)) : Archive := fun id =>
  (chain.find? fun entry => decide (scheme.txHash entry.1 = id)).map fun entry =>
    ⟨entry.1, entry.2⟩
def currentArchive : Archive := archiveOf honest
def builtArchive : Archive := archiveOf earlier

def withServed (archive : Archive) (id : Bytes) (served : Option ServedTx) : Archive :=
  fun query => if query = id then served else archive query

-- The provider serves a forged mint under the merge's id.
def substitutedArchive : Archive := withServed currentArchive (idOf 4) (some ⟨[9], true⟩)

-- The session that built the cache no longer serves the abandoned transfer: the entry for it is stale.
def staleBuilt : Archive := withServed builtArchive (idOf 7) none

def fuel : Nat := 30
def starts : List OutRef := [ref 5 0, ref 6 0]
-- Entered on its ordinary branch now; the cached item is the invalid one.
def branchStart : OutRef := ref 8 0

-- The oracle: the ids a walk to the mints reaches over a chain, read from the chain's own bodies
-- and flags by a closure of fixed depth, never from the walk. A reference is followed when its
-- output carries the token on the branch the ledger flag gives; a valid mint ends a path.
def carrying (chain : List (Bytes × Bool)) (r : OutRef) : Bool :=
  match chain.find? fun entry => decide (scheme.txHash entry.1 = r.txId) with
  | none => false
  | some entry =>
    match scheme.decodeBody entry.1 with
    | none => false
    | some body => (body.effectiveOutput entry.2 r.index).any scheme.carries

def spent (chain : List (Bytes × Bool)) (r : OutRef) : List OutRef :=
  match chain.find? fun entry => decide (scheme.txHash entry.1 = r.txId) with
  | none => []
  | some entry =>
    match scheme.decodeBody entry.1 with
    | none => []
    | some body =>
      if entry.2 = true ∧ body.mintsToken = true then []
      else (body.effectiveInputs entry.2).filter (carrying chain)

def closure (chain : List (Bytes × Bool)) : Nat → List OutRef → List OutRef
  | 0, refs => refs
  | n + 1, refs => closure chain n (refs ++ refs.flatMap (spent chain))

def oracleIds (chain : List (Bytes × Bool)) (from' : List OutRef) : List Bytes :=
  ((closure chain 8 from').filter (carrying chain)).map (·.txId) |>.eraseDups

-- The ids behind an item, as the production walk from a reference lists them; the cache holds
-- what the walk to the mints produced.
def cacheEntry (item : FrontierItem) (from' : OutRef) : FrontierItem × List Bytes :=
  (item, match walkToMints scheme builtArchive fuel selected [from'] with
    | .ok walk => walk.visited
    | .error _ => [])

-- Three entries: the merge, reached by the current walk; the abandoned transfer of the rolled-back
-- branch, never reached; and the two-branch transaction on its collateral branch, which the
-- current chain has as valid and the walk enters on its ordinary branch.
def mergeEntry : FrontierItem × List Bytes := cacheEntry (idOf 4, true) (ref 4 0)
def abandonedEntry : FrontierItem × List Bytes := cacheEntry (idOf 7, true) (ref 7 0)
def collateralEntry : FrontierItem × List Bytes := cacheEntry (idOf 8, false) (ref 8 1)
def cache : Cache := [mergeEntry, abandonedEntry, collateralEntry]
def frontier : List FrontierItem := cache.map Prod.fst

-- The chain around rollbacks: a canonical branch of five points, the points a fork replaces them
-- with, and a canonical branch of two. The security parameter is a variable in the statements;
-- these fixtures pick one for a journey and for a witness, never a model.
def p (n : Nat) : Chainpoint := ⟨[0], n, [200, n.toUInt8]⟩
def q (n : Nat) : Chainpoint := ⟨[0], n, [210, n.toUInt8]⟩
def mainChain : Chain := [[p 0, p 1, p 2, p 3, p 4]]
def shortChain : Chain := [[p 0, p 1]]
def fork : Branch := [q 3, q 4]
-- The block each cached item was verified in.
def blockOf : FrontierItem → Option Chainpoint := fun item =>
  if item = (idOf 4, true) then some (p 2) else if item = (idOf 5, true) then some (p 4) else none

end Lockness.Counterexamples.FrontierExamples
