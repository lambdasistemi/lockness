import Lockness.Context
import Lockness.Completeness

namespace Lockness

-- The two index trees: outputs by address and outputs by asset.
inductive Tree where
  | address
  | asset
  deriving DecidableEq, Repr

-- The three observations a two-tree scheme provides; none of them is computed from a ledger.
structure TwoTreeScheme where
  -- The one value the anchor signs per block, from the two tree roots.
  combine : Root → Root → Root
  -- The hash of a stored output's object bytes: the leaf value stored under its keys.
  outputHash : Bytes → Bytes
  -- Whether a witness proves that a key maps to a value under a tree root.
  checkLeaf : Witness → Root → IndexKey → Bytes → Bool

-- Every field is provider data.
structure MemberAnswer where
  point : Chainpoint
  addressRoot : Root
  assetRoot : Root
  output : Bytes
  witness : Witness
  deriving DecidableEq, Repr

-- The tree and key are the terminal's request, never read from the answer.
structure MemberClaim where
  point : Chainpoint
  ledgerRoot : Root
  tree : Tree
  key : IndexKey
  entry : TxIn × TxOut
  deriving DecidableEq, Repr

-- The root the answer offers for the requested tree.
def MemberAnswer.treeRoot (answer : MemberAnswer) : Tree → Root
  | .address => answer.addressRoot
  | .asset => answer.assetRoot

-- The answer is checked under the accepted root only: its point, the combination of its two tree
-- roots, the decoded output and its leaf in the requested tree. Every failure is the same refusal.
def verifyMember (policy : Policy) (scheme : TwoTreeScheme) (acceptedRoot : Root)
    (selectedPoint : Chainpoint) (tree : Tree) (key : IndexKey) (answer : MemberAnswer) :
    Except Refusal MemberClaim :=
  if answer.point = selectedPoint then
    if scheme.combine answer.addressRoot answer.assetRoot = acceptedRoot then
      match policy.decodeObject answer.output with
      | none => .error (.evidenceFailure selectedPoint)
      | some entry =>
        if policy.objectBytes entry = answer.output then
          if scheme.checkLeaf answer.witness (answer.treeRoot tree) key (scheme.outputHash answer.output) = true then
            .ok ⟨selectedPoint, acceptedRoot, tree, key, entry⟩
          else .error (.evidenceFailure selectedPoint)
        else .error (.evidenceFailure selectedPoint)
    else .error (.evidenceFailure selectedPoint)
  else .error (.evidenceFailure selectedPoint)

-- Root acceptance in context first; the checking root is never read from the answer.
def acceptMember (policy : Policy) (scheme : TwoTreeScheme) (publications : List Publication)
    (selectedPoint : Chainpoint) (tree : Tree) (key : IndexKey) (answer : MemberAnswer) :
    Except Refusal MemberClaim :=
  match acceptContextRoot policy publications selectedPoint with
  | .error refusal => .error refusal
  | .ok root => verifyMember policy scheme root selectedPoint tree key answer

-- The honest root is the combination of the honest tree roots.
def CombinedRootHonest (scheme : TwoTreeScheme) (honestRoot : Chainpoint → Root)
    (honestTreeRoot : Chainpoint → Tree → Root) : Prop :=
  ∀ p, honestRoot p = scheme.combine (honestTreeRoot p .address) (honestTreeRoot p .asset)

-- Equal combinations have equal address roots and equal asset roots.
def CombineBinding (scheme : TwoTreeScheme) : Prop :=
  ∀ a b a' b', scheme.combine a b = scheme.combine a' b' → a = a' ∧ b = b'

-- A leaf that checks against an honest tree root is an honest leaf.
def LeafSound (scheme : TwoTreeScheme) (honestTreeRoot : Chainpoint → Tree → Root)
    (honestLeaf : Chainpoint → Tree → IndexKey → Bytes → Prop) : Prop :=
  ∀ p tree w key value, scheme.checkLeaf w (honestTreeRoot p tree) key value = true →
    honestLeaf p tree key value

-- An honest leaf's value is the hash of a stored output's object bytes, under a key of that
-- output in that tree's layout.
def TreesEndAtStore (policy : Policy) (scheme : TwoTreeScheme) (ledger : Ledger)
    (layouts : Tree → KeyLayout) (honestLeaf : Chainpoint → Tree → IndexKey → Bytes → Prop) :
    Prop :=
  ∀ p tree key value, honestLeaf p tree key value →
    ∃ entry ∈ ledger p, key ∈ layouts tree entry ∧ value = scheme.outputHash (policy.objectBytes entry)

def OutputHashBinding (scheme : TwoTreeScheme) : Prop := Function.Injective scheme.outputHash

def MemberSoundness
    (operation : Policy → TwoTreeScheme → List Publication → Chainpoint → Tree → IndexKey →
      MemberAnswer → Except Refusal MemberClaim) : Prop :=
  ∀ policy scheme publications selectedPoint tree key answer claim (ledger : Ledger)
    honestRoot honestTreeRoot honestLeaf layouts,
    HonestRootCorrespondence policy publications honestRoot →
    CombinedRootHonest scheme honestRoot honestTreeRoot → CombineBinding scheme →
    LeafSound scheme honestTreeRoot honestLeaf →
    TreesEndAtStore policy scheme ledger layouts honestLeaf →
    OutputHashBinding scheme → ObjectEncodingFaithful policy →
    operation policy scheme publications selectedPoint tree key answer = .ok claim →
    claim.point = selectedPoint ∧ claim.ledgerRoot = honestRoot selectedPoint ∧
      claim.tree = tree ∧ claim.key = key ∧
      claim.entry ∈ ledger selectedPoint ∧ key ∈ layouts tree claim.entry

end Lockness
