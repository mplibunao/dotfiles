# Run ledger: speech daemon and voice

Request: the dotfiles slices (2, 7 and 8) of the speech notifications plan in the claude-toolkit repository · Plan: `docs/exec-plans/active/2026-12-21-speech-notifications-kokoro-retry.md` in that repository

The run installs the `ccctl` speech daemon as a login service, packages the Qwen voice worker and its model with Nix, and takes `terminal-notifier`, `starship` and `whisper-cpp` from the primary nixpkgs pin. All three are applied in one switch. The run also records the changed approval rule for switches.

| Item | Outcome | Agent session | Commits |
|------|---------|---------------|---------|
| 1. The speech daemon runs as a login service (plan slice 2) | done | pair · Dotfiles 1/3: speech daemon login service | `Start the ccctl speech daemon at login` |
| 2. `terminal-notifier`, `starship` and `whisper-cpp` come from the primary pin (plan slice 8) | pending | | |
| 3. The Qwen voice worker and its model are Nix packages (plan slice 7) | pending | | |
| 4. One approval covers the switches of a piece of work, and it is asked at the start | pending | | |

## Run decisions

- Decision: the three slices are built on one branch and applied in one switch. Source: user.
- Decision: the `sudo` password for that switch was asked through a private prompt before the run started, and checked at once. Source: user.

## 1. The speech daemon runs as a login service

- Decision: Home Manager's `launchd.agents` installs the job `com.mp.ccctl.ttsd`, turned on by `mp.kokoroTts.daemon.enable` alone. It replaces the `home.file` plist, which was a link into the Nix store that nothing loaded. The job keeps its arguments (`ttsd run --check-deps`), `RunAtLoad`, the restart after a failed exit only, and the 10-second throttle. Source: approved plan, slice 2.
- Decision: `daemon.enable` now defaults to off, and the path assertion moved under it. Source: approved plan.
- Decision: the job starts the daemon through `/usr/bin/env -u` for `ANTHROPIC_BASE_URL`, `ANTHROPIC_AUTH_TOKEN` and `ANTHROPIC_API_KEY`. launchd gives a job that starts after the `com.mp.cli-proxy-env` agent the login session's copy of the proxy variables. The daemon reads the session's values at each summary and falls back to its own copy when the session has none, so a copy from its start would keep summaries on the proxy after the route is turned off. Source: review finding, checked on this Mac by variable name.
- Decision: the job sets no socket path, temporary folder or `PATH`. The daemon's own defaults are the paths the hooks use, the binary is compiled, and it calls `say`, `afplay` and `launchctl` by absolute path. The worker variables are set only when `mp.kokoroTts.enable` is on. Source: implementing agent's judgment.
- Decision: an activation entry creates `~/.claude/ccctl/tts` with mode 0700 before `setupLaunchAgents`, because launchd opens the log file before the daemon has created its folder. Source: approved plan.
- Decision: the item had no refactor review of its own. The change is about 90 lines in one module, and item 3 rewrites the worker half of the same module, so one refactor review covers the module after item 3. Source: orchestrator judgment.
- Evidence: `nix flake check --no-build --all-systems` passes and the host evaluates. `darwin-rebuild build` succeeds, and the comparison with the live system adds only the job's plist. The level 3 dry run prints the folder creation and the plist install. The rendered plist passes `plutil -lint`.
- Known limit: when `~/.claude/scripts/ccctl` is missing, as on a new Mac before claude-toolkit's `setup.sh` has run, launchd retries every 10 seconds until it exists.
- After the switch: the daemon that was started by hand in a tmux session must stop, or the job fails every 10 seconds because the socket is taken.
