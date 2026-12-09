# Resume: devnet-provider ticket owner (lockness-services #11, repository renamed from lockness-ledgers)

- Ticket owner launch: claude --dangerously-skip-permissions --model claude-opus-5-5 --effort high, pane %289,
  window lockness-ledgers-ms4-devnet-provider (session lockness-v1).
- Issue https://github.com/lambdasistemi/lockness-services/issues/11 (milestone M2, with #10, #13 anchor, #14 rename).
  Plan: plan/plan.md, plan/models.md (incl. NOTE-001 library-split constraint), plan/tasks.md, touch-list.md,
  plan/spec.md (committed as specs/11-devnet-provider/spec.md).
- Local clone /code/lockness-ledgers (not moved; origin = https://github.com/lambdasistemi/lockness-services).
- S0 rename: MERGED 640275a (PR 15). Site verified https://lambdasistemi.github.io/lockness-services/sizing/ 200.
  writer-s0 retired. Merge slot returned.
- S1 devnet-harness: worktree /code/lockness-ledgers-issue-11, branch feat/devnet-harness, draft PR
  https://github.com/lambdasistemi/lockness-services/pull/12. Pushed: 83f2b7f (spec, will rebase with S1 commits).
  commit-owner-s1 pane %294 (claude sonnet-5.5 high), rebased on 640275a, RED commit 3a01155 (was a2e95d1).
  auditor-s1 pane %290 (codex gpt-6.2-sol high), checkpoint mode, worktree /code/lockness-ledgers-issue-11-audit.
  Gate gate/s1.md sha256 499bf53941aaae3c.
  Reviews: 001 red @a2e95d1 BLOCKED (docs check sees body links as navigation) -> commit-owner NOTE-003, one repair.
- Questions: Q-001 runner store (resumed, fixed), Q-002 merge slot t14 (resumed, merged).
- Next action: forward the next REVIEW-REQUESTED to auditor-s1 inbox (NOTE-00N), forward verdicts back; push
  only with every checkpoint approved; then hosted CI, MERGE-READY t11-s1, Q merge slot. Then S2.
- Standing procedure (A-003): before each hosted run, evaluate refs/pull/<N>/merge (and main's new head after a
  merge) locally: detached worktree, `nix eval .#packages.x86_64-linux.archive-scan.drvPath`, check-validity 0.
- S1 pushed 216ca65 (reviews 001-006 approved); hosted rerun of 48383308546 in progress.
