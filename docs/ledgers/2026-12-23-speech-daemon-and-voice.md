# Run ledger: speech daemon and voice

Request: the dotfiles slices (2, 7 and 8) of the speech notifications plan in the claude-toolkit repository · Plan: `2026-12-21-speech-notifications-kokoro-retry.md`, under `docs/exec-plans/` in that repository

The run installs the `ccctl` speech daemon as a login service, packages the Qwen voice worker and its model with Nix, and takes `terminal-notifier`, `starship` and `whisper-cpp` from the primary nixpkgs pin. All three are applied in one switch, whose result is under [The switch](#the-switch). The run also records the changed approval rule for switches.

| Item | Outcome | Agent session | Commits |
|------|---------|---------------|---------|
| 1. The speech daemon runs as a login service (plan slice 2) | done | pair · Dotfiles 1/3: speech daemon login service | `Start the ccctl speech daemon at login` |
| 2. `terminal-notifier`, `starship` and `whisper-cpp` come from the primary pin (plan slice 8) | done | engineer · Dotfiles 2/3: packages from the primary pin | `Take terminal-notifier, starship and whisper-cpp from the primary pin` |
| 3. The Qwen voice worker and its model are Nix packages (plan slice 7) | done | pair · Dotfiles 3/3: Qwen voice worker and model as Nix packages | `Package the Qwen voice worker and its model with Nix` |
| 4. One approval covers the switches of a piece of work, and it is asked at the start | done | engineer · Dotfiles 2/3: packages from the primary pin (same session) | `Ask for switch approval at the start of the work` |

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

## 2. `terminal-notifier`, `starship` and `whisper-cpp` come from the primary pin

- Decision: the overlay in `hosts/m5-mbp/configuration.nix` that took the three packages from the `nixpkgs-pre2611` input is removed, with the `specialArgs` entry that carried that input to the host. The input itself stays in `flake.nix`, because Hunk still follows it. Source: approved plan, slice 8.
- Decision: the item had no refactor review. The change deletes 27 lines and rewrites two comments, so it adds no structure to simplify. Source: orchestrator judgment.
- Evidence: all three packages come from `cache.nixos.org` as `arm64` builds, so no link step runs on this Mac. `nix flake check --no-build --all-systems` passes and the host evaluates. `darwin-rebuild build` succeeds, and the level 3 dry run and level 1 pass.
- Evidence: the comparison with the live system shows `terminal-notifier` 2.0.0 to 3.1.0, `whisper-cpp` 1.8.4 to 1.9.5, and a newer `starship`, 1.27.0. It adds `llama-cpp` 1.1.0 (31.2 MiB), which `whisper-cpp` 1.9.5 depends on. The only removals are older second copies of `bash`, `gettext`, `libiconv`, `libunistring`, `openssl`, `pcre2`, `sdl2-compat` and `sdl3`, each of which stays at its newer version.
- Evidence: the three tools, run from the build's store paths before the switch. `starship prompt` exits 0 with this repository's `starship.toml`. `whisper-cli` loads `ggml-large-v3-turbo.bin` on Metal and transcribes a test file. `terminal-notifier` 3.1.0 accepts the six options `ccctl` passes and returns in 0.07 seconds, and a second notification in the same group replaces the first. macOS asked for no permission, because 3.1.0 keeps the bundle ID of 2.0.0.
- Review finding, fixed: `docs/architecture/hosts.md` still told the reader to keep `specialArgs`, and a comment in `packages/cli-proxy-api/default.nix` pointed at the deleted overlay comment.
- Not verified before the switch: that a click on a banner runs its command. The check needs a click, and macOS knows two copies of the app under one bundle ID until the 2.0.0 store path is collected.
- Deferred: the comment in `packages/cli-proxy-api/default.nix` dates the nixpkgs pin to 2026-07-11, and the lock file's pin is from 2026-11-30. ADR-026 still says that this Mac's linker crashes, and the retry in `docs/investigations/2026-12-21-kokoro-linker-retry.md` linked without a crash. Neither is part of this item.

## 3. The Qwen voice worker and its model are Nix packages

- Decision: `packages/mlx-audio` builds `mlx-audio` 0.6.12 from its GitHub tag. `mlx` comes from nixpkgs' `mlx-bin` with the Metal runtime for macOS 26, because nixpkgs builds its own `mlx` package without Metal, and that build runs on the CPU alone. `mlx-bin` has wheels for Python 3.13 and 3.14 only, so the worker runs on the default `python3`. The plan expected `python312Packages.mlx`. Source: measured by the implementing agent.
- Decision: no other package was written. Three version floors are relaxed: `filelock` and `urllib3`, which upstream raises for the security of its network code while the worker opens no connection, and the build's `setuptools`. Source: a measured build failure and the implementing agent's judgment.
- Decision: the model is its own package, `packages/qwen3-tts-model`. It holds the twelve files that the loader reads from `mlx-community/Qwen3-TTS-12Hz-1.7B-CustomVoice-8bit` at one pinned revision, with one fetch for each file. The hashes were computed from the copy already on this Mac, after each file was checked against the revision's published git blob ID or LFS SHA-256. The two weight files were added to the Nix store from that copy, so they were not downloaded again. Source: implementing agent, following `docs/architecture/repository-layout.md`.
- Decision: `modules/kokoro-tts/kokoro-worker.py` is rewritten from the draft worker that the planning probe ran on this Mac, outside this repository. It keeps the language `english`, clears MLX's cache after every request, and writes one WAV file for each line, through a temporary file. Its wrapper sets the model folder and the Hugging Face offline variables and runs `python -I`, and the worker checks for the model before it imports anything. The ONNX environment, the NLTK data, the Kokoro model and the CoreML option are removed. Source: approved plan, and review findings for the input handling.
- Decision: `mp.kokoroTts.enable` is on. The module's storage warning is removed, because it would print on every build, and the size is in the module header and in `docs/architecture/storage.md`. Source: implementing agent's judgment.
- Decision: one refactor review covered items 1 and 3. It found one simplification, a direct reference to the worker script, which is applied. Source: refactor review finding.
- Evidence: the worker, built with Nix and run from the store with network access denied and an empty home folder, printed `ready` after 2.4 seconds and wrote six WAV files of 1.3 to 14.6 seconds. No file was played. `whisper.cpp` transcribed each one back to its sentence, apart from names such as "Nix".
- Evidence: memory, as the macOS footprint, was 3.3 GB between lines and 11.4 to 11.9 GB at the peak of a 14.6-second line. The probe's draft worker measured 3.2 GB and 8 to 11 GB.
- Evidence: the daemon and the worker together, without sound. A scratch daemon ran this Mac's `ccctl` binary under a sandbox profile that forbids starting `afplay` and `say`, with a private home, socket and audio folder. The worker started under the daemon's supervisor and was ready in 3.4 seconds. Two lines were synthesized into the private folder, and playback failed with the sandbox's refusal. The queue was empty afterwards, and no worker process remained after the shutdown.
- Evidence: `nix flake check --no-build --all-systems` passes and the host evaluates. `darwin-rebuild build` succeeds. The comparison with the live system removes nothing and adds 3.96 GiB for this item: 2.87 GiB of model and 1.09 GiB of Python packages. The level 3 dry run passes, and the rendered job's only variable is `CCCTL_KOKORO_WORKER_BIN`.
- Known limit: the first start of the worker after a new build or a macOS update took 32.8 seconds while Metal compiled its kernels, and the daemon waits 20 seconds for `ready`. That one line goes to `say`. Later starts took 2.4 to 4.7 seconds.
- Not verified: a cold download of the two weight files, playback through the speakers, which the checks excluded on purpose, and the job as launchd starts it. The last two need the switch.
- Rollback: set the provider to `say` first, with `ccctl tts provider set say`, because that setting is stored outside Nix.

## 4. One approval covers the switches of a piece of work, and it is asked at the start

- Decision: the first rule in `AGENTS.md` and a new paragraph in level 4 of `docs/architecture/command-ladder.md` carry the wording the user approved. The password prompt opens at the start of a piece of work, and the approval covers that work's switches, retries and rollbacks. Before, one approval covered one attempt of one build, so a run that nobody watched stopped at the switch. Source: user.
- Decision: the passages that still described the old timing were changed to agree. They are two sentences in level 4, the paragraph about testing from the live checkout in "Switching from a branch", the retry sentence in `.claude/skills/bootstrap/references/bootstrap-runbook.md`, and three lines in `docs/architecture/runbooks/opencode-repoprompt.md`. The ten-minute limit for an unanswered prompt is removed, because the live checkout now changes only after the approval. Source: implementing agent's wording, checked by a review.
- Decision: the item had no refactor review, because it changes prose only. Source: orchestrator judgment.
- Evidence: every Markdown link in the repository still resolves, apart from the template placeholder in the ADR index, which was broken before. A search found no other passage that tells an agent to ask right before the switch or again before a retry.
- Deferred: two points in the approved wording that the review raised, left as written. The password file is deleted "after the run's last switch", and a run knows which switch was its last only once the checks after it pass. A rollback builds nothing, so "its own build and comparison" names no check for it.
- Deferred: "Switching from a branch" does not say what to do with the live checkout after a switch from it fails or is rolled back. The older text did not say either.

## The switch

- Evidence: one switch ran from this branch, at the commit before this entry, after the checks before switching passed on that commit: the flake check, the host evaluation, the build, the level 3 dry run and level 1. The comparison with the live system showed the additions and version changes that items 1 to 3 record, and removed only the older second copies that item 2 lists. `hosts/m5-mbp/homebrew.nix` is unchanged on the branch. The switch added four commands to the `PATH` and removed none: `kokoro-say`, `kokoro-worker`, and `parakeet-cli` and `parakeet-quantize` from `whisper-cpp` 1.9.5.
- Evidence: the login service. `~/Library/LaunchAgents/com.mp.ccctl.ttsd.plist` is a regular file that passes `plutil -lint`. While the daemon that had been started by hand still held the socket, the job exited with "A daemon is already listening" and launchd retried. Once that daemon was shut down, the job's next start took the socket within 8 seconds, and the job's process ID is the one the daemon reports.
- Evidence: the daemon's environment has no `ANTHROPIC_` variable. Its only `CCCTL_` variable is `CCCTL_KOKORO_WORKER_BIN`, which points at the worker in the Nix store. `ccctl tts summarizer test`, which uses the daemon's own runner, returned a summary from the model in 1.8 seconds.
- Evidence: the installed worker, started from the `PATH` with a private temporary folder, reported `ready` after 6.0 seconds, which is inside the 20 seconds the daemon waits.
- Evidence: `terminal-notifier` 3.1.0, `starship` 1.27.0 and `whisper-cli` 1.9.5 on the `PATH` are `arm64` builds, and `starship prompt` exits 0 from Fish. Before the switch, the user clicked a notification that 3.1.0 had sent, and the click ran its command. That was the one check item 2 could not make.
- Not verified: a line spoken through the speakers by the service, because the run played no sound. The session coming to the front after a click on a real `ccctl` notification. The service starting by itself after a login or a restart of the Mac.
- Decision: the password file was deleted after this switch, as the run's last. A rollback would ask for the password again. Source: `docs/architecture/command-ladder.md`, level 4.
