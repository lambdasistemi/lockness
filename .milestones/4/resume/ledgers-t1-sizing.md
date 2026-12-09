# Resume: ledgers-t1-sizing (lockness-services #1) — PARKED 2026-12-09T19:00Z

Ticket owner pane %283 (resumed context). No live seats (all retired, .retired-workers), no worktrees of this lane.
Repository is now lambdasistemi/lockness-services (local checkout /code/lockness-ledgers, do not move).

## Done today since NOTE-016

- #7 profiled (receipt /srv/prod-hot/lockness-sizing/profile-7/README.md); cause in chain-follower; filed
  https://github.com/lambdasistemi/chain-follower/issues/30; fixed and merged: chain-follower PR 31, merge
  ef0f45dd1a3961621f32527c652a748efa20c17c (MERGED t1f). Pin bump lockness-services PR 16, merge
  1e4ea68a02e494e298e40167b7e017bc46b0df6d (MERGED t1g). lockness-services #7 still open (PR 16 said "Part of #7"):
  the fix is measured in production (below); closing it is the desk's call.
- Mainnet archive scan resumed on archive-scan 1e4ea68 (/srv/prod-hot/lockness-sizing/bin/archive-scan-1e4ea68): old pid
  3443546 SIGINT 18:49:23Z; new pid 1622243 reached the tip 18:56:10Z (slot 205276274), 3346 blocks in 382.6 s (8.7 blocks/s
  vs 0.07 before). db 75382475885 bytes. All recorded in mainnet/archive/run.env. Initial-scan time: pending (two
  invocations). Archive rows at the tip: pending until archive-sizes can read without opening read-write (#8) or the desk
  allows a 75 GB copy (NOTE-017 forbids large-state copies now).
- #264 rerun (preprod asset-tree, pid 3849863) exited 16:53:09Z during restore (SDU read timeout under host load 552-822);
  A-015: left stopped, db kept; filed https://github.com/lambdasistemi/cardano-utxo-csmt/issues/268. Preprod asset-tree row:
  pending with reason at next publish.

## Parked on (NOTE-020)

Mainnet address-tree sync, container lockness-sizing-utxo-mainnet, pid 1003320 (f513705), since 2026-12-08T19:09:14Z: the
uninterrupted-sync-from-genesis measurement. NEVER stop, restart or signal it. Samplers: its own pid 1004167
(mainnet/samples.tsv) and the #264-columns sampler pid 2061663 (/srv/prod-hot/lockness-sizing/mainnet-264/samples.tsv).
At 18:57Z slot 183.66M of 205.28M, 12-14M slots/h -> replay starts about 20:40Z; replay length unknown (preprod 2 h 50 min).

Wake: first "Journal replay" line, first "phase=Following" line, /ready ready:true, the process gone, or any channel note.
On wake: capture restore/replay/ready phase times from sync.log and samples (single process: run.env pid/proc_start
434027665); at the switch, journal `NOTE 264 transition passed|stalled <receipt>` with the #264 table columns; if it dies,
journal at once with evidence, do not restart. No heavy job in the 30 minutes around the switch.

## Earlier state (09:35Z)
Updated 2026-12-09T09:35Z. Ticket owner pane %246 (resumed context).

## Slice D: MERGED (PR 9, merge 1ee271b0b372f311d57f4ee92000675a603b0c03)

- Published preprod: archive initial-scan time (15004.378 s), archive/copy/lineage column bytes + original db du -sb
  4173479596, archive fetch answer/latency, address-tree answer/proof/latency. D3 lineage read-back CUT (pending: a
  read-back may return an output spent later in the same slot).
- Seats retired (commit-owner-d, auditor-d, both in .retired-workers); worktrees removed; branch deleted local and remote;
  `git worktree list` shows main only. Scratch copy of the archive db deleted.
- Issues filed today: #7 (scanner near-tip slowdown: ~0.8 blocks/s inside the stability window), #8 (read subcommands
  open the db read-write; until fixed, archive recipes run on a copy, disk figure = original du -sb before any open).

## Wake condition and next slice (E)

Earliest of: preprod asset-tree sync (pid 3849863, API 127.0.0.1:18182, data preprod-assets) reports ready with a point;
mainnet archive scan (pid 3443546) writes scan-summary.json at the tip; mainnet address sync reaches the tip.
Slice E then: preprod asset-tree row (leaf count, disk, memory at tip, phases if one process start); mainnet archive rows +
initial-scan time via `just archive-duration mainnet` (run on a copy per #8); mainnet address-tree figures if at tip.
Same seats (approved team), fresh roots commit-owner-e / auditor-e, landing rule carried.

## Slice D plan (preprod archive, lineage, request rows; preprod archive initial-scan time)

- Mandate mandate/slice-d.md (sha256 060cd5d3…), touch list section "Slice D", owner gate table gate/slice-d-owner-table.md;
  auditor-d writes auditor-d/gate-table.md, then the ticket owner synthesizes gate/slice-d.md and sends commit-owner-d
  inbox/NOTE-001-gate-frozen.md.
- Worktree /code/lockness-ledgers-issue-1-archive, branch feat/preprod-archive-rows, base 55bb8ad. Audit worktree
  /code/lockness-ledgers-issue-1-archive-audit (detached).
- Seats: commit-owner-d pane %247 (claude sonnet 5.5 high), auditor-d pane %248 (codex gpt-6.2-sol high). Both START 06:48Z.
- Preprod archive scan finished 06:44:51Z at the tip (one process, 5507919 blocks, slot 141115485); its sampler exited.
- Next: synthesize gate, forward checkpoints, accept, push PR, merge slot. Then park for the asset-tree sync / mainnet archive.
  Near-tip scanner slowdown filed: https://github.com/lambdasistemi/lockness-ledgers/issues/7.

## Previous state (parked 06:16Z)

- Role: ticket owner. Launch: `claude --dangerously-skip-permissions --model claude-opus-5-5 --effort high` in window
  `lockness-ledgers-ms4-t1-sizing` (session `lockness-v1`). Runtime root: /home/paolino/.orch-runtime/lockness/v1/ledgers-t1-sizing.
- Repository lambdasistemi/lockness-ledgers, issue #1 (open). Merged: PR 4 slice A (fd823ca), PR 5 slice B (d50ec4f), PR 6 slice C
  (55bb8ad). Report: https://lambdasistemi.github.io/lockness-ledgers/sizing/ — preprod address tree at tip measured (2.2 GiB disk,
  902.0 MiB memory, slot 141111625); fits section; all other cells pending with reasons.
- No worktrees, no open branches, no live seats (all retired, listed in .retired-workers). Main checkout /code/lockness-ledgers at 55bb8ad.

## Next change (slice D, one PR, "Closes #1" only if every remaining cell is measured or honestly pending)

1. Asset-tree row, preprod: from the asset-tree sync below (cardano-utxo-csmt 75f99e02): leaf count of the asset tree, disk and memory at
   tip, its phases (one process start -> phase times publishable). Mainnet asset row stays pending (no time to sync).
2. Archive and lineage rows, preprod: from /srv/prod-hot/lockness-sizing/preprod/archive-final once scan-summary.json exists:
   archive-sizes, archive-fetch-sample, lineage-sample (Singular policy 64adbd9c…), request-sample from outputs-sample.txt
   (ARCHIVE_DIR=archive-final), and the archive initial-scan time from run.env + continuity.tsv + scan-summary.json (single process
   proof: pid 1171606 proc_start 436701007, rows every minute, alive=1 until the summary). Auditor-c's verdict-006.md holds the
   failure cases that recipe must refuse (no alive row; more than one invocation in any source).
3. Mainnet archive rows and initial-scan time: same, from /srv/prod-hot/lockness-sizing/mainnet/archive (pid 3443546 proc_start
   435884916, 8da5d32 build, SpaceBudz policy d5e6bf05…), when its scan reaches the tip.
4. Mainnet address tree: initial sync and tip footprint only if the sync reaches the tip (single process since 19:09:14Z) — otherwise
   stays pending.
Rules carried: duration only for one recorded process start; a live file read once from a snapshot; same slot -> same hash; every
published cell has raw readings with sha256, chain point and host.json; landing rule (second block cuts the line).

## Long runs (do NOT restart; read run.env / samples / logs first)

| run | process | data | state at 06:14Z |
|---|---|---|---|
| mainnet address sync | container lockness-sizing-utxo-mainnet pid 1003320 (f513705) | /srv/prod-hot/lockness-sizing/mainnet | slot 76.2M / 205.2M; will not reach tip before 2026-12-10 at this rate |
| preprod address service | container lockness-sizing-utxo-preprod pid 4175320 (restarted 01:29:15Z) | /srv/prod-hot/lockness-sizing/preprod (samples-restart.tsv) | following the tip |
| preprod asset-tree sync | binary pid 3849863 (75f99e02) | /srv/prod-hot/lockness-sizing/preprod-assets, API 18182 | slot 13.6M / 141.1M; expected ready ~11:00Z (restore + replay) |
| preprod archive scan (published) | pid 1171606 (5f8786b) + continuity.sh pid 1176363 | /srv/prod-hot/lockness-sizing/preprod/archive-final | slot 141.096M, slow near-tip tail (~0.5 blocks/s), summary within ~1 h |
| mainnet archive scan | pid 3443546 (8da5d32) + continuity.sh pid 2117116 | /srv/prod-hot/lockness-sizing/mainnet/archive | 8.28M blocks, slot 82.4M, ~150 blocks/s; near-tip slowdown expected; tip ~18-19Z |

Samplers stop their service at their ceilings (address syncs: 32 GB free floor; preprod restart: RSS 20 GB / available 16 GB). Host
/srv/prod-hot 137 GB free at 06:14Z. A factual bug for the near-tip scanner slowdown (stability-window hypothesis, untested) is still to
file in lockness-ledgers once preprod's full rate curve exists.

## Wake condition

Earliest of: preprod archive scan writes scan-summary.json (expected within ~1 h), or the preprod asset-tree sync reports ready with a
recorded point (~11:00Z). Then start slice D with fresh seats (approved team). Mainnet archive at tip (~18-19Z) completes slice D.

## Open questions / debt

- None upward. Debt: docs-site presentation extras (palette switch, diagrams, speech); the retained-points curve and rollback cost need
  cardano-utxo-csmt #251/#252; address-filtered copy tracked in #1; near-tip scanner slowdown bug to file.
- Bug filed: https://github.com/lambdasistemi/cardano-utxo-csmt/issues/264 (post-replay stall; did not recur on restart).
