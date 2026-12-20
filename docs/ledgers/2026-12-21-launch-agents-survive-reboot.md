# Run ledger: LaunchAgents survive a reboot

Request: none · Plan: `prompt-exports/oracle-plan-2026-12-21-005333-launchagents-survive-604f.md` (a working file, not committed)

After the upgrade to macOS 27.3 (build 26C62) and a reboot on 2026-12-20, `com.mp.cli-proxy-api`, `com.mp.cli-proxy-dashboard`, and `com.mp.executor` were not loaded at login. `com.mp.cli-proxy-env` did load and published the proxy route while nothing listened on port 8317, which broke Claude Code. The run set out to make the three agents load at login without changing who restarts them during a switch.

| Item | Outcome | Agent session | Commits |
|------|---------|---------------|---------|
| 1. Install the three plists as regular files that wait for `/nix/store` | done | pair · Orchestrate 1/2: LaunchAgent plists as guarded regular files | `Install the CLIProxyAPI, dashboard, and Executor LaunchAgents as regular files` |
| 2. Update the docs that describe the mechanism | done | engineer · Orchestrate 2/2: Docs for regular-file LaunchAgents | `Document how the LaunchAgent plists are installed` |

## 1. Install the three plists as regular files that wait for `/nix/store`

- Evidence (2026-12-21, before the change): the three failing plists in `~/Library/LaunchAgents` were symlinks into `/nix/store`, and their programs had no `/bin/wait4path /nix/store` guard. The two agents that loaded, `com.mp.cli-proxy-env` and AeroSpace, were regular `0444` files that run `/bin/sh -c '/bin/wait4path /nix/store && exec ...'`. `sfltool dumpbtm` listed all five as enabled and allowed, so Background Task Management hadn't disabled any. The comparison changes both things at once, so it doesn't show which one failed first on that boot. The change fixes both.
- Decision: the modules install their own plist copies and keep their own loaders, instead of moving to Home Manager's `launchd.agents`. `launchd.agents` reloads an agent whose plist changed, which would restart a running Executor and start a stopped one. Source: approved plan.
- Decision: no definition ID in the job environment. Executor's restart advice compares the installed plist with the new one before replacing it. Source: orchestrator judgment; the ID added state to solve a problem a file comparison already solves.
- Decision: no check that classifies what is already at the plist path. The three labels belong to these modules, so the install replaces whatever is there. Source: orchestrator judgment; a foreign file at one of these paths isn't a case this Mac has.
- Decision: disabling a module boots the job out and removes the plist, with no bounded wait for deregistration. Source: orchestrator judgment.
- Decision: the env agent stays independent of the API's health. A health gate would change what the route means and wouldn't cover an outage after publication. Source: approved plan.
- Decision: `modules/kokoro-tts/default.nix` keeps its `home.file` plist. The module is disabled on this host. Source: approved plan.
- Decision: each module installs its plist in its own activation entry, between `linkGeneration` and `onFilesChange`, before any loader. A proxy reload that fails the switch then can't leave Executor's plist unwritten. Source: review finding.
- Decision: Executor's activation snippets moved to `modules/executor/launch-agent.nix` so `tests/launch-agent-reload-test.sh` can render them without evaluating the host. Source: implementing agent's judgment.
- Decision: a cleanly stopped Executor whose plist changed is told to `bootout` and `bootstrap` instead of `kickstart`, because a kickstart starts the definition launchd already loaded. Only the printed advice changed. Source: implementing agent's judgment.
- Decision: review findings not applied: writing the plist through a temporary file and a rename, treating a failed `launchctl print` as unknown instead of not loaded, and repairing the file mode when the content already matches. Home Manager's own agent install and the existing loaders behave the same way, and none of these has failed here. Source: orchestrator judgment.
- Decision: refactor findings applied: the loaders no longer name `linkGeneration`, which their install entry already follows, and the helper that boots a job out before deleting its plist is named `unloadAndRemove`. Not applied: removing the test's second case, which predates this run, and decoding `ProgramArguments` in the test, which needs a plist decoder the Linux CI runner lacks. Source: refactor review.
- Evidence: in the pinned Home Manager, `checkLinkTargets` checks only files the new generation installs, and `linkGeneration` removes the previous generation's links before the install entries run, so the first switch from the symlinks has no file in the way. `setupLaunchAgents` handles only agents declared through `launchd.agents`.
- Evidence (2026-12-21): `tests/launch-agent-reload-test.sh` and the three other `tests/cli-proxy-*-test.sh` scripts pass. `scripts/nix-verify --host m5-mbp --to 3` passes, and its dry run removes the three old links, installs the three copies, reloads each proxy once, and only prints restart commands for Executor. `nix store diff-closures /run/current-system ./result` prints nothing. `plutil -lint` accepts the three generated plists, which differ from the live ones only in `ProgramArguments`.
- Deferred: after a rollback to a generation from before this change, Home Manager moves the regular plists to `<label>.plist.backup`, and a second rollback fails until those backups are removed. Not tested: whether launchd loads a `.plist.backup` file at login.
- Evidence (2026-12-21, live switch from this branch on `m5-mbp`): the switch succeeded. The three plists in `~/Library/LaunchAgents` are regular `0444` files that pass `plutil -lint` and run their programs behind `/bin/wait4path /nix/store`. Both proxies were reloaded once and run from the new definition. Executor kept the process it had before the switch, and the switch printed the `bootout` and `bootstrap` commands for it. The `live-doctor.sh` script from the `verify-cli-proxy` skill in the `cli-proxy-dashboard` repository passed every check, and Executor answered on port 4788.
- Deferred: a reboot is the only proof that the three agents load at login, and none has happened since the switch. After the next one, run the check in `docs/architecture/troubleshooting.md` under "A LaunchAgent is missing after a reboot" before bootstrapping anything by hand.
- Deferred: Executor still runs the definition launchd loaded before the switch. launchd reads the new plist at the next login, or when the printed commands are run.

## 2. Update the docs that describe the mechanism

- Decision: `docs/architecture/dotfiles-mapping.md` owns the description of how the plists are installed. The CLIProxyAPI runbook and the troubleshooting doc link to it. Source: orchestrator judgment.
- Decision: no ADR. The change is reversible and keeps the decisions in ADR-019 and ADR-026. Source: approved plan, checked against the rule in `docs/architecture/docs-and-records.md`.
- Evidence: a review checked each statement against the modules and ended with nits, and a second agent's pass over the three docs and this ledger found nothing.
- Deferred: the Executor runbook in the private claude-toolkit repository, `mcp-configs/executor-gateway.md`, still names the program as the profile's `executor` without the `/bin/sh` wrapper, and tells the reader to boot the job out by hand before disabling the module, which a switch now does.
