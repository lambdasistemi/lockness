import Lockness.TwoTree
import Lockness.ContextProofs
import Lockness.RootProofs

namespace Lockness

-- Every answer accepted against the combined root names an output stored at the selected point,
-- under the requested key of the requested tree.
theorem accept_member_sound : MemberSoundness acceptMember := by
  intro policy scheme publications selectedPoint tree key answer claim ledger honestRoot
    honestTreeRoot honestLeaf layouts correspondence combined binding leafSound ends hashBinding
    faithful accepted
  unfold acceptMember at accepted
  split at accepted
  · cases accepted
  · rename_i root inContext
    have rootHonest : root = honestRoot selectedPoint :=
      acceptRoot_honest policy publications selectedPoint root honestRoot
        (acceptContextRoot_in_context policy publications selectedPoint root inContext).1
        correspondence
    unfold verifyMember at accepted
    split at accepted
    · split at accepted
      · rename_i pointEq combination
        split at accepted
        · cases accepted
        · rename_i entry decoded
          split at accepted
          · rename_i roundTrip
            split at accepted
            · rename_i leaf
              cases accepted
              -- The accepted combination is the honest one, so binding fixes both answered roots.
              have halves := binding _ _ _ _
                (combination.trans (rootHonest.trans (combined selectedPoint)))
              have treeEq : answer.treeRoot tree = honestTreeRoot selectedPoint tree := by
                cases tree
                · exact halves.1
                · exact halves.2
              rw [treeEq] at leaf
              -- The leaf checks against an honest root, so it ends at a stored output's hash.
              have honest := leafSound selectedPoint tree answer.witness key
                (scheme.outputHash answer.output) leaf
              obtain ⟨stored, inLedger, keyIn, valueEq⟩ := ends selectedPoint tree key _ honest
              have outputEq : answer.output = policy.objectBytes stored := hashBinding valueEq
              have entryEq : entry = stored := faithful (roundTrip.trans outputEq)
              subst entryEq
              exact ⟨rfl, rootHonest, rfl, rfl, inLedger, keyIn⟩
            · cases accepted
          · cases accepted
      · cases accepted
    · cases accepted

-- Whatever check fails, the refusal is evidenceFailure at the selected point.
theorem verify_member_refusal (policy : Policy) (scheme : TwoTreeScheme) (acceptedRoot : Root)
    (selectedPoint : Chainpoint) (tree : Tree) (key : IndexKey) (answer : MemberAnswer)
    (refusal : Refusal)
    (failure : verifyMember policy scheme acceptedRoot selectedPoint tree key answer = .error refusal) :
    refusal = .evidenceFailure selectedPoint := by
  unfold verifyMember at failure
  split at failure
  · split at failure
    · split at failure
      · cases failure; rfl
      · split at failure
        · split at failure
          · cases failure
          · cases failure; rfl
        · cases failure; rfl
    · cases failure; rfl
  · cases failure; rfl

theorem verify_member_refuses_wrong_point (policy : Policy) (scheme : TwoTreeScheme)
    (acceptedRoot : Root) (selectedPoint : Chainpoint) (tree : Tree) (key : IndexKey)
    (answer : MemberAnswer) (wrong : answer.point ≠ selectedPoint) :
    verifyMember policy scheme acceptedRoot selectedPoint tree key answer =
      .error (.evidenceFailure selectedPoint) := by
  simp [verifyMember, wrong]

theorem verify_member_refuses_combination (policy : Policy) (scheme : TwoTreeScheme)
    (acceptedRoot : Root) (selectedPoint : Chainpoint) (tree : Tree) (key : IndexKey)
    (answer : MemberAnswer)
    (wrong : scheme.combine answer.addressRoot answer.assetRoot ≠ acceptedRoot) :
    verifyMember policy scheme acceptedRoot selectedPoint tree key answer =
      .error (.evidenceFailure selectedPoint) := by
  unfold verifyMember
  split
  · rfl
  · rfl

theorem verify_member_refuses_undecodable (policy : Policy) (scheme : TwoTreeScheme)
    (acceptedRoot : Root) (selectedPoint : Chainpoint) (tree : Tree) (key : IndexKey)
    (answer : MemberAnswer) (undecodable : policy.decodeObject answer.output = none) :
    verifyMember policy scheme acceptedRoot selectedPoint tree key answer =
      .error (.evidenceFailure selectedPoint) := by
  unfold verifyMember
  split
  · split
    · simp [undecodable]
    · rfl
  · rfl

theorem verify_member_refuses_round_trip (policy : Policy) (scheme : TwoTreeScheme)
    (acceptedRoot : Root) (selectedPoint : Chainpoint) (tree : Tree) (key : IndexKey)
    (answer : MemberAnswer) (entry : TxIn × TxOut)
    (decoded : policy.decodeObject answer.output = some entry)
    (differs : policy.objectBytes entry ≠ answer.output) :
    verifyMember policy scheme acceptedRoot selectedPoint tree key answer =
      .error (.evidenceFailure selectedPoint) := by
  unfold verifyMember
  split
  · split
    · simp [decoded, differs]
    · rfl
  · rfl

theorem verify_member_refuses_leaf (policy : Policy) (scheme : TwoTreeScheme)
    (acceptedRoot : Root) (selectedPoint : Chainpoint) (tree : Tree) (key : IndexKey)
    (answer : MemberAnswer)
    (failed : scheme.checkLeaf answer.witness (answer.treeRoot tree) key
      (scheme.outputHash answer.output) ≠ true) :
    verifyMember policy scheme acceptedRoot selectedPoint tree key answer =
      .error (.evidenceFailure selectedPoint) := by
  unfold verifyMember
  split
  · split
    · split
      · rfl
      · split
        · rfl
        · rfl
    · rfl
  · rfl

-- A refusal of root acceptance in context is acceptMember's refusal, ahead of any answer check.
theorem accept_member_context_precedence (policy : Policy) (scheme : TwoTreeScheme)
    (publications : List Publication) (selectedPoint : Chainpoint) (tree : Tree)
    (key : IndexKey) (answer : MemberAnswer) (refusal : Refusal)
    (refused : acceptContextRoot policy publications selectedPoint = .error refusal) :
    acceptMember policy scheme publications selectedPoint tree key answer = .error refusal := by
  unfold acceptMember
  rw [refused]

theorem accept_member_refusal_cases (policy : Policy) (scheme : TwoTreeScheme)
    (publications : List Publication) (selectedPoint : Chainpoint) (tree : Tree)
    (key : IndexKey) (answer : MemberAnswer) (refusal : Refusal)
    (failure : acceptMember policy scheme publications selectedPoint tree key answer =
      .error refusal) :
    refusal = .noRoot selectedPoint ∨ refusal = .evidenceFailure selectedPoint := by
  unfold acceptMember at failure
  split at failure
  · rename_i rejected
    cases failure
    exact acceptContextRoot_refusal policy publications selectedPoint _ rejected
  · exact Or.inr (verify_member_refusal policy scheme _ selectedPoint tree key answer refusal failure)

-- Inversion: an accepted claim is verifyMember's, under the root that root acceptance in context
-- returned.
theorem accept_member_checks_under_root (policy : Policy) (scheme : TwoTreeScheme)
    (publications : List Publication) (selectedPoint : Chainpoint) (tree : Tree)
    (key : IndexKey) (answer : MemberAnswer) (claim : MemberClaim)
    (success : acceptMember policy scheme publications selectedPoint tree key answer = .ok claim) :
    ∃ root, acceptContextRoot policy publications selectedPoint = .ok root ∧
      verifyMember policy scheme root selectedPoint tree key answer = .ok claim := by
  unfold acceptMember at success
  split at success
  · cases success
  · rename_i root accepted
    exact ⟨root, accepted, success⟩

end Lockness
