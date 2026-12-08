# Functions

| Function | Arguments | Result |
| --- | --- | --- |
| verifyMember | policy : Policy; scheme : TwoTreeScheme; acceptedRoot : Root; selectedPoint : Chainpoint; tree : Tree; key : IndexKey; answer : MemberAnswer | Except Refusal MemberClaim |
| acceptMember | policy : Policy; scheme : TwoTreeScheme; publications : List Publication; selectedPoint : Chainpoint; tree : Tree; key : IndexKey; answer : MemberAnswer | Except Refusal MemberClaim |
| walkLineage | scheme : LineageScheme; archive : Archive; fuel : Nat; selectedPoint : Chainpoint; start : OutRef | Except Refusal (List Bytes) |

The tree and key are the terminal's request, never read from the answer. The checking root of
verifyMember is an argument; acceptMember gives it provenance through acceptContextRoot. Every
refusal carries the selected point.

MemberSoundness quantifies arbitrary answers, schemes, ledgers, layouts and honest trees and
concludes: claim point is the selected point, claim root is the honest root there, tree and key are
the requested ones, the entry is in the ledger at the selected point and is stored under the key in
that tree's layout.

LineageCompleteness quantifies arbitrary archives and fuel and concludes, for an accepted walk from
the reference of a live output carrying the token: the last id is a mint of the token, and an id is
in the result exactly when it is the hash of a valid honest body up to the point that outputs the
token. Exact quantified statements are fixed in the slice contract.
