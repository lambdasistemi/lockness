# The seam without sessions

Issue: https://github.com/lambdasistemi/lockness/issues/58. Design references: issue #43 (section "Version one"), issue #41.

## User stories

- As an application developer reading the chain through the seam, I ask each read at a chain point I name, or at the tip when my provider cannot name points, and every answer tells me the point it was read at. I do not open, keep or lose a session. A provider that no longer holds my point refuses the read by name, and I ask again at a point it holds.
- As a provider, I serve reads at the points I hold, say which points those are and when each will next move, and publish my capability profile as an ordinary query.
- As a terminal, I check an answer bound to a named point under the root I accepted for that point, whatever reads came before it.

## Acceptance

1. Format version two sits beside `contracts/seam/v1`, which is unchanged: its CDDL, example corpus and manifest pass `./tools/check-cddl.sh` in hosted CI, and so does version one.
2. Version two has no acquisition, no session record and no session identifier.
3. Every request names its network. The state reads (`outputs`, `protocol-parameters`, `network-time`, `script-registered`, `mint-record`, `history`, `inclusion`) also name a chain point or the tip.
4. Every answer states its network and the point the provider read at (`at`): the point asked, the point a tip read resolved to, or that the read was at a tip the provider does not name. For an archive read it is the provider's archive position at the time of the read; for a provider read, the provider's tip.
5. The archive reads by identifier (`transactions`, `lineage`) name no point in the request; an identifier the archive does not hold is answered "not found as of the answer's point", never refused and never a proof of absence. An archive answer's point carries no witness and binds no snapshot.
6. The provider-level reads (`tip`, `served-network`, `profile`, `points`) name no point. `profile` returns the capability profile; `points` returns each held point with the seconds since its cursor last moved or jumped and its expected next move, exact in blocks and estimated in seconds.
7. A read at a point the provider does not hold, or one that finishes after its point retired, is refused `unavailable-point` with the network and the point. `session-ended` is removed and nothing replaces it.
8. A witness appears only on a state-read answer whose `at` names a point.
9. The seam and chainpoints pages, the decisions record and the constitution say the same, with their speech companions; `./tools/check-docs.sh` passes.
10. The Lean model has no sessions: point-bound reads and the refusal of a point not held replace `Session.lean` and the statements that depend on session lifetime; proofs are re-proved or restated with a counterexample; the lineage walk binds no point; `./tools/check-model.sh` passes in hosted CI.

## Limits

- The transport (#14), questions about what a terminal can ever learn (#44), and which points a ledger provider retains and how its cursors move are outside this change; this change fixes only how held points are reported.
- The expected next move is an estimate in seconds; only its block count is exact.
