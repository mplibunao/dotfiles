# Run ledger: Executor and CLIProxyAPI upgrades

Request: none · Plan: `executor-cli-proxy-upgrades-2026-12-29.md`

This run upgrades CLIProxyAPI from 8.1.38 to 8.1.40, moves the usage dashboard's four Management API calls from `/v0/management` to `/v8/management` before upstream retires `/v0` on 2027-01-01, and upgrades the Executor MCP gateway from 1.6.11 to the 1.6.12 security release.

| Item | Outcome | Agent session | Commits |
|------|---------|---------------|---------|
| 1. CLIProxyAPI 8.1.40 runs live and the unchanged dashboard stays healthy | done | engineer · Orchestrate 1/3: CLIProxyAPI 8.1.40 pin; engineer · Refactor: CLIProxyAPI 8.1.40 pin | `Upgrade CLIProxyAPI to 8.1.40` |
| 2. The dashboard calls only `/v8/management` routes and runs from merged `main` | pending | | |
| 3. Executor 1.6.12 runs live with the runbook's service, approval and client gates recorded | pending | | |

## Run-wide decisions

- Decision: the order is CLIProxyAPI, then the dashboard, then Executor. The dashboard is built and tested against the proxy version that runs live, and Executor goes last because it takes every MCP client offline and allows no agent dispatch from runbook step 1 to step 8. Source: approved plan.
- Decision: both dotfiles pins go on one branch, `feature/executor-cli-proxy-upgrades`, in one pull request, with a separate switch for each. A second branch would have to stack on the first anyway, and separate switches keep each rollback independent and keep a proxy reload failure from leaving Executor booted out. Source: orchestrator judgment, choosing between the plan's two proposals.
- Decision: the branch is stacked on `feature/tinycast-mlx-audio-bv-updates` (pull request #53), which is stacked on `feature/hunk-upstream-v0.26.0` (#52), because the live system was switched from #53. A build from `main` would revert hunkdiff, TinyCast, mlx-audio and bv. Until the stack merges, any other dotfiles switch has to come from this branch too. Source: user decision, applied from the live generation.
- Decision: the dashboard item changes the four routes, their tests, and the verify harness's route references and pinned proxy version. The harness's routing journey that starts a second dashboard against one proxy is fixed only if the isolated proof needs it. Source: orchestrator judgment.
- Decision: Executor's documented 119 rules (81 approve, 38 require-approval) are the drift check before the upgrade. The catchall check after reclassification uses the reconciled counts, and the runbook records them. Source: approved plan.

## 1. CLIProxyAPI 8.1.40 runs live and the unchanged dashboard stays healthy

- Evidence, before dispatch: both 8.1.40 `checksums.txt` hashes (`darwin_aarch64`, `linux_amd64`) match independent `nix store prefetch-file` downloads. `defaultClaudeFingerprintUserAgent` is `claude-cli/2.1.354 (external, cli)` at both v8.1.38 and v8.1.40. The 8.1.39 and 8.1.40 release notes list fixes only, and upstream's config, access and command code and `config.example.yaml` are the same at both tags.
- Evidence, before dispatch: v8.1.38 already registers the four `/v8/management` routes the dashboard needs (`/credentials`, `/credentials/fields`, `/observability/usage/queue`, `/requests/api-call`), and the queue route reads `count`. On the live 8.1.38 proxy, `GET /v8/management/credentials` returned 200 with the account list under `files`. Item 2 therefore doesn't depend on item 1, and a later proxy rollback to 8.1.38 doesn't break a v8 dashboard.
- Decision: the three statements that client keys go in `access.api-keys` (runbook, `modules/cli-proxy/api.nix`, `scripts/cli-proxy-runtime-config`) no longer name a release, because no upgrade step kept that label current. The fingerprint sentence keeps its release, because the upgrade step reads that value at the tag. Source: refactor review.
- Decision: "Upgrade CLIProxyAPI" now says the switch reloads the proxy job, and it ends with two checks. `pgrep -lf 'bin/cli-proxy-api --config'` shows the store path the job runs. `CLI_PROXY=1 claude-launch -p ok </dev/null` makes one request through the proxy whatever the saved route is, because a plain `claude` can answer through the Claude.ai login. Source: refactor review.
- Decision: the refactor reviewers' proposal to drop the upstream reasoning from the two code comments was not taken, because each comment explains the code beside it. Source: orchestrator judgment, with the second reviewer's agreement.
- Decision: the orchestrator made the last three runbook wording edits directly instead of dispatching them, because each was one sentence that a reviewer had already specified. Source: orchestrator judgment.
- Evidence, checks: `nix build .#packages.aarch64-darwin.cli-proxy-api` prints `CLIProxyAPI Version: 8.1.40`. `nix-verify --host m5-mbp --to 3` passes, and its dry run reloads only the proxy's LaunchAgent. `tests/cli-proxy-runtime-config-test.sh` passes. `nix store diff-closures` against the live system shows only `cli-proxy-api: 8.1.38 → 8.1.40`.
- Evidence, after the switch from this branch on 2026-12-29: activation logged that the proxy's loaded definition wasn't this generation's plist and reloaded it. The job runs one process from the `cli-proxy-api-8.1.40` store path, which is the only listener on port 8317. `CLI_PROXY=1 claude-launch -p ok` answered in 4 seconds, as it did on 8.1.38 just before the switch. The dashboard's live doctor passed every check against 8.1.40: client key refused without it and accepted with it, management API 200, dashboard `proxyOk=true`, `usageError=null`, `fixture=false`. Claude requests recorded for the day rose from 9,619 to 9,640 with failures unchanged, and the proxy still lists both DeepSeek models.
- Deferred: the comment in `packages/cli-proxy-api/default.nix` about running the Linux binary describes a one-time check at packaging, but reads as if it ran on every upgrade.

## Parked decisions

- When can MP be present for the Executor upgrade window, which needs about an hour with every MCP client closed? Options: today after item 2, or a scheduled time. Recommendation: after item 2's pull request is open. Blocks: item 3 runbook steps 1 to 8.
