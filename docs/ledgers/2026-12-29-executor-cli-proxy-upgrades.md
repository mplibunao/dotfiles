# Run ledger: Executor and CLIProxyAPI upgrades

Request: none · Plan: `executor-cli-proxy-upgrades-2026-12-29.md`

This run upgrades CLIProxyAPI from 8.1.38 to 8.1.40, moves the usage dashboard's four Management API calls from `/v0/management` to `/v8/management` before upstream retires `/v0` on 2027-01-01, and upgrades the Executor MCP gateway from 1.6.11 to the 1.6.12 security release.

| Item | Outcome | Agent session | Commits |
|------|---------|---------------|---------|
| 1. CLIProxyAPI 8.1.40 runs live and the unchanged dashboard stays healthy | done | engineer · Orchestrate 1/3: CLIProxyAPI 8.1.40 pin; engineer · Refactor: CLIProxyAPI 8.1.40 pin | `Upgrade CLIProxyAPI to 8.1.40` |
| 2. The dashboard calls only `/v8/management` routes and runs from merged `main` | partial | pair · Orchestrate 2/3: dashboard v8 management routes; engineer · Refactor: dashboard v8 routes | cli-proxy-dashboard `feature/management-v8-routes`: `Call the CLIProxyAPI v8 management routes` (pull request mplibunao/cli-proxy-dashboard#27) |
| 3. Executor 1.6.12 runs live with the runbook's service, approval and client gates recorded | done | pair · Orchestrate 3/3: Executor 1.6.12 preflight; orchestrator for the outage | `Upgrade Executor to 1.6.12` |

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

## 2. The dashboard calls only `/v8/management` routes and runs from merged `main`

- Decision: the four calls move as follows, with no `/v0` fallback: the account list to `GET /v8/management/credentials`, the usage queue to `GET /v8/management/observability/usage/queue?count=N`, the priority write to `PATCH /v8/management/credentials/fields`, and the Claude usage fetch to `POST /v8/management/requests/api-call`. Each v8 route calls the same upstream handler as its v0 route. Source: approved plan, with the routes read in the v8.1.38 and v8.1.40 sources.
- Decision: the dashboard's types don't gain the fields v8 adds to the account list. Source: approved plan.
- Evidence: in the v8.1.40 source, the v8-only token path applies only to Antigravity accounts, so a Claude account's token resolves the same way on v0 and v8. Source: the implementing agent's reading, confirmed by the orchestrator in `resolveTokenForAuthWithOptions`.
- Decision: the wire test answers each route on its own and answers anything else with 404. It asserts the queue's method, path, `count=200` and bearer, that the queue reply was accepted (`usageError` null), and that the Claude usage envelope decoded, because the preferred account depends on its window. It waits on the success-only routing log. Deliberate breakages of the envelope decoding, the queue reply and the PATCH response each fail it. Source: refactor review.
- Decision: the verify skill and README forbid reading the usage queue yourself at any path, because 8.1.40 still serves the same destructive queue at the old `/v0` path. Source: refactor review.
- Decision: `isolated.sh` treats the dashboard as ready only when it also reports no usage error. Source: refactor review.
- Evidence, checks: `pnpm check`, `pnpm test` (78 tests), `pnpm build` and `git diff --check` pass. The isolated daily-usage journey on 8.1.40 recorded exactly the 3 requests sent with `usageError=null`. The isolated soonest-reset journey logged one priority `set`, `[claude-usage]` windows on the stale account, and the 403 line naming the v8 path. The isolated proxy's log shows only v8 list, queue and fields calls.
- Evidence, dev mode on real logins: the v8 list and queue returned 200 through the real dashboard. The Claude usage fetch on a real account wasn't proven, because both dev Claude logins' refresh tokens had expired (`invalid_grant`). An api-call for a fake account through the real 8.1.40 handler to a local echo server returned the same envelope as v0 with the token substituted.
- Evidence, dev run after the logins were renewed: both dev Claude logins had refresh tokens. Every Management call the branch's dashboard made was a v8 route returning 200: the credentials list, the usage queue, two `requests/api-call` usage fetches and two `credentials/fields` writes. Both accounts showed `[claude-usage]` windows. One `claude -p` request made two `/v1/messages` calls, and the dashboard counted 2. The pull request is marked ready for review. The live check waits for the merge, because `cli-proxy-dashboard-setup` deploys only `main`.
- Deferred: the overlay forwards any route that isn't `api-call`, so a future api-call route without that substring would reach the real proxy. The sign-in hint matches `invalid grant` but not `invalid_grant`. A failed response-body read in `proxy.ts` loses the route name. The v8.0.53 provenance comments in `src/shared/types.ts` and `test/present.test.ts` describe upstream constants that weren't re-read at 8.1.40.

## 3. Executor 1.6.12 runs live with the runbook's service, approval and client gates recorded

- Decision: no approval-rule writes. The 119 rules (81 approve, 38 require-approval, ending in the org `*` catchall) stay as they are, and a new tool falls under the catchall. Source: user.
- Decision: the outage went ahead even though T3 Code starts an OpenCode bridge every 5 to 10 minutes; turning off T3's provider update checks didn't stop it. RepoPrompt was quit. To keep the window short, the backup ran right after the bootout, and the checks looked for a fallback daemon before the backup and after the switch. None appeared. This departs from the plan, which says to stop when a maintenance client recreates a bridge. Source: user, who asked for the upgrade to finish tonight.
- Decision: the agent rotated the access key, inside the window and with the command's output discarded, because the preflight agent exposed the key in its session log. The runbook assigns rotation to MP. Source: user.
- Decision: the approval checks reuse the 1.6.11 upgrade's method, an approve and a decline of `executor.coreTools.policies.list` through the catchall. They send no Slack or Jira writes. Source: user, who ruled out writes to other people and work systems.
- Evidence, preflight on 1.6.11:
  - Release: `v1.6.12` is tag commit `52d9e09e`. The archive's SHA-256 is `ed0031d8…`, confirmed by GitHub's digest, a download and the Nix prefetch, and its SRI is `sha256-7QAx2Cod…`.
  - Sources: every one passed a read. shadcn needed the runbook's npm warm-up first.
  - Remote URLs: credential-free probes got 401 without a redirect.
  - Rules: the audit matched 119/81/38.
- Evidence, switch: the closure diff showed only `executor: 1.6.11 → 1.6.12`, and the switch loaded the job on the 1.6.12 binary.
- Evidence, service checks after the switch, after the key rotation and after the takeover:
  - one listener on 4788
  - key file `0600`
  - both health calls return 200
  - unauthenticated `/mcp` returns 401
  - `server.json` names the launchd PID
  - one daemon
- Evidence, cold fallback and takeover: with the service booted out, an Inspector bridge started a fallback daemon and listed `execute`, `skills` and `resume`. `launchctl bootstrap` replaced it with one launchd-owned daemon, and a fresh Inspector list matched.
- Evidence, the key: after the rotation, the key file differs from the pre-upgrade backup.
- Evidence, catalogs and reads: every namespace's catalog is identical to the preflight snapshot (terraform 9, slack 5, shadcn 7, atlassian 41, jam 40, sentry 86, computer-history 5, executor 36), so nothing needed reclassifying. All seven representative reads passed on 1.6.12.
- Evidence, approvals: two `policies.list` calls paused through the catchall. With MP's permission, the agent approved the first and declined the second through the signed-in dashboard, because they were read-only test calls. After the approval, a separate Inspector `resume` completed the call, and the audit matched: 119 rules (81 approve, 38 require-approval), `*` last, the shadcn read still approve, and no exact rule for the core tool. After the decline, `resume` returned the decline error with no data.
- Evidence, clients: after RepoPrompt reopened, Claude Code, Codex, Cursor and Antigravity each reported their Executor tools in a fresh session.
- Evidence, records: a claude-toolkit pull request updates the runbook's pins and adds a 1.6.12 section to the validation record.
- Deferred:
  - The per-client approval and delayed-`resume` checks, and artifact rendering. They weren't repeated, as with 1.6.11.
  - Two Sentry rules name tools that are gone from the catalog: `execute_sentry_tool` and `search_sentry_tools`.

## Parked decisions

- Merge the dashboard pull request mplibunao/cli-proxy-dashboard#27? Not until it is validated on real accounts, and then only after MP says it is reviewed and approved. It is a draft until then. Blocks: item 2's deploy. Answer: validated on real accounts in the dev run; ready for review, and the merge waits for MP's approval.
- Renew the two dev Claude logins with `cli-proxy-api --config ~/.local/state/cli-proxy-dev/proxy-config.yaml --claude-login`, so the dev dashboard's first routing pass fetches Claude usage on real accounts? Recommendation: yes. It is the only check that is sure to run the Claude usage fetch on this branch, because the live proxy fetches usage only for Claude accounts whose quota is stale. Blocks: item 2's validation. Answer: MP renewed both logins.

- When can MP be present for the Executor upgrade window, which needs about an hour with every MCP client closed? Options: today after item 2, or a scheduled time. Recommendation: after item 2's pull request is open. Blocks: item 3 runbook steps 1 to 8. Answer: MP had already said go; it starts today, and MP entered the sudo password for step 5.
