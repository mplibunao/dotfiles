# Run ledger: surf OpenAI gateway removal

Request: none · Plan: none

This run removed the LaunchAgent that ran the OpenAI gateway from my fork of surf-cli. I had stopped using the fork and gone back to the official package.

| Item | Outcome | Commits |
|------|---------|---------|
| 1. Remove the gateway from the configuration | done | Remove the surf OpenAI gateway LaunchAgent |
| 2. Switch and stop the loaded job | done | |

## 1. Remove the gateway from the configuration

- Decision: delete `modules/surf-openai-gateway/` instead of disabling it. Source: my request.
- Decision: remove the dashboard module's warning about sharing a port with the gateway, since no other configured service uses 8787. Source: agent judgment.
- Decision: leave [ADR-026](../decisions/026-cliproxyapi-prebuilt-launchagent.md) as merged. It mentions the gateway and port 8787 as they were on its date. Source: [Docs and records](../architecture/docs-and-records.md).
- Evidence: the gateway's log had 936 requests since 2026-08-26, and the gateway rejected each one as unauthorized. RepoPrompt CE had a custom provider at `http://127.0.0.1:8787`, used by one workspace. I deleted that provider in the app on 2026-11-30.
- Evidence: `nix flake check --no-build --all-systems` passed and `darwin-rebuild build` succeeded. `nix store diff-closures` against the live system showed one difference: `com.surf.openai-gateway.plist` removed.

## 2. Switch and stop the loaded job

- Evidence (2026-11-30): `darwin-rebuild switch` from the branch succeeded and removed the link `~/Library/LaunchAgents/com.surf.openai-gateway.plist`.
- One-time step: launchd kept the loaded job after the switch, because the module placed the plist as a plain `home.file` entry and had no activation step for the job. `launchctl bootout gui/$(id -u)/com.surf.openai-gateway` stopped it.
- Evidence (2026-11-30): after that, `launchctl list` had no `com.surf.openai-gateway` and nothing listened on 127.0.0.1:8787. The CLIProxyAPI, dashboard, and Executor agents were still running.
- Decision: keep the fork checkout in `~/references/ai/surf-cli` and the log folder `~/.local/state/surf/`. Source: agent judgment. Deleting them wasn't part of the request.
