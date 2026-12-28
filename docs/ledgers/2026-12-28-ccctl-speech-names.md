# Run ledger: ccctl speech names

Request: none · Plan: `oracle-plan-2026-12-28-111643-plan-ccctl-speech-na-2506.md`

This run renames everything that says Kokoro without meaning the Kokoro voice, across the speech module here and `ccctl` in the claude-toolkit repository (`mplibunao/claude-tooling` on GitHub), and installs both changes on the Mac together. The claude-toolkit side keeps its own ledger, `docs/ledgers/2026-12-28-ccctl-speech-names.md` in that repository.

| Item | Outcome | Agent session | Commits |
|------|---------|---------------|---------|
| 1. `ccctl` uses the new speech names (claude-toolkit) | done | pair · Orchestrate 1/2: ccctl speech names | In the claude-toolkit repository, branch `feature/ccctl-tts-names`: `refactor(ccctl): drop Kokoro from the speech daemon's shared names` |
| 2. The speech module and client use the new names | done | engineer · Orchestrate 2/2: dotfiles speech names | `Rename the speech module, its options and its client` |
| 3. Both changes run together on the Mac, and no generic Kokoro name is left | done | orchestrator | `Record the speech rename's switch and live checks` |
| 4. The daemon answers hooks at the coding tools' priority, and its voice workers give way | done | engineer · Orchestrate 6/6: daemon priority and low-priority workers | `Run the speech daemon at the coding tools' priority and keep its voice workers below it` |

## Decisions for the whole run

- Decision: the module folder becomes `modules/ccctl-speech`, the options `mp.ccctlSpeech`, and the client `kokoro-say` becomes `ccctl-say`. The worker variable for the temporary folder becomes `CCCTL_TTS_TMP_DIR`, and the client's default socket `ttsd.sock`. Names that mean the Kokoro voice stay, such as `kokoro-tts-worker`, `CCCTL_TTS_KOKORO_WORKER_BIN` and `packages/kokoro-tts-model`. No compatibility for the old names. Source: user, with the names from the approved plan.
- Decision: `kokoro-say` is renamed, not removed. It sends a request with no engine named, so the daemon uses the configured voice and its fallback, while `ccctl speak` uses `say` unless told a model and then uses only that model. Source: approved plan.
- Decision: this branch starts from `feature/surf-video-ffmpeg` (pull request #49), because the live system runs that branch, and a switch from a branch without it would remove the `surf-host-node` command that Surf's launcher needs. Source: orchestrator judgment.
- Decision: records keep the names they had at the time. Source: orchestrator judgment.

## 2. The speech module and client use the new names

- Decision: the client's messages say "speech daemon", because the daemon serves both voices. Source: implementing agent's judgment.
- Decision: the comment on the workers' environment names only `CCCTL_TTS_TMP_DIR`, because that is the only `CCCTL_TTS_` variable the daemon passes to a worker. Source: implementing agent's judgment.
- Evidence, checks: `nix flake check --no-build --all-systems`, the system evaluation, `nix-verify --host m5-mbp --to 3` (nothing reformatted) and `darwin-rebuild build` exit 0. Compared with the live system, both closures hold 826 paths: only `kokoro-say` and its fish completions leave, replaced by `ccctl-say` and its completions. Both worker wrappers, their scripts and the daemon's launchd job are rebuilt; the model, `audio.cpp` and `mlx-audio` packages are unchanged, and `surf-host-node` stays.
- Evidence, the built workers, run one at a time with a private `CCCTL_TTS_TMP_DIR` and no playback: Qwen answered ready with 9 voices and wrote a 0.96-second 24 kHz mono WAV that isn't silent; Kokoro answered ready with 28 voices and wrote a 1.60-second one. Each exited 0 after its input closed.
- Evidence, the client: against a stand-in socket under a private home folder, the default socket path and `CCCTL_TTS_SOCKET` both received the request. A refused request and a missing socket exit 1 with the new messages.
- Evidence, the search: outside records, every remaining "kokoro" names the Kokoro voice, its worker or script, its model package, `KOKORO_TTS_MODEL` or `CCCTL_TTS_KOKORO_WORKER_BIN`.
- Review: the implementing agent's review found nothing above nit level. The refactor review found no opportunity worth taking; sharing the workers' temporary-folder check would add packaging for two separate scripts.
- Deferred: `docs/investigations/2026-12-21-kokoro-linker-retry.md` links to `modules/kokoro-tts/default.nix`, which no longer exists. Investigations aren't updated, so that link stays dead.

## 3. Both changes run together on the Mac, and no generic Kokoro name is left

- Evidence, the switch: the branch build was compared again after its commit. Against the live system, only `kokoro-say` and its fish completion leave, replaced by `ccctl-say` and its completion. `nix-verify --to 3` passed, and nothing in `homebrew.nix` changed. The switch from this branch's worktree exited 0, with the `ccctl` build from the claude-toolkit branch installed just before it, and the live system is the compared build.
- Evidence, the live checks: the daemon started with the new worker store paths and the socket `ttsd.sock`. Qwen and Kokoro each played a test line and `ccctl-say` played one with the configured voice, all three heard on the Mac; `kokoro-say` is gone from the command path, a real question notification showed its banner, and `surf-host-node` still runs Node with ffmpeg. The claude-toolkit ledger, `docs/ledgers/2026-12-28-ccctl-speech-names.md` in that repository, holds the full record.
- Evidence, the search: outside records, every remaining "kokoro" names the Kokoro voice, its worker or script, its model package, `KOKORO_TTS_MODEL` or `CCCTL_TTS_KOKORO_WORKER_BIN`.

## 4. The daemon answers hooks at the coding tools' priority, and its voice workers give way

- Decision: the speech daemon's launchd agent sets `ProcessType = "Interactive"`, and both voice workers start under `/usr/sbin/taskpolicy -c utility`. Source: user, after an investigation found that launchd ran the daemon at scheduling priority 20, below the coding tools' 31, so it answered hooks after `ccctl`'s 40 ms budget when the Mac was busy. In private tests a daemon at 31 missed 0 of 400 hook handoffs, against 30 of 400 at 20.
- Decision: `taskpolicy -c utility`, not `nice`, because `nice` left the workers at 31. Source: implementing agent's measurement.
- Evidence: `nix flake check --no-build --all-systems`, `nix-verify --host m5-mbp --to 3` and `darwin-rebuild build` exit 0, and `nix store diff-closures` shows no package change. The built agent has `ProcessType = "Interactive"`, and otherwise differs from the live one only in the two worker paths.
- Evidence: with the new wrappers both workers run at priority 20, where the live workers already run today, instead of rising with the daemon to 31. In a CPU-only test against 16 busy processes, a thread under the setting took 8 to 16 seconds, against about 0.8 seconds without it. Lines took about as long to make as before: Kokoro 0.63 against 0.67 seconds per line, Qwen 0.64 against 0.70 seconds per second of audio, under load averages of 11 to 22.
- Deferred: `ccctl` stops a voice worker that isn't ready within 20 seconds. That limit already fails on a busy Mac: one Qwen load took 18.1 seconds on 28 December, and the log holds about 30 load timeouts from 25 to 27 December. Whether to raise it waits for a day of load times after the switch.
- Review: the implementing agent's review and two follow-ups found nothing above nit level, and the refactor review found nothing.
- Evidence, after the switch from this branch with the claude-toolkit build installed: the daemon runs at priority 31 on `ttsd.sock`, both workers at 20, `ccctl doctor` exits 0, and the log had no "handoff failed" line in the first minutes, against about 500 a day before. Kokoro loaded in 6.3 seconds and played its test line. Qwen missed the 20-second load limit twice, at load averages of 24 and 29, so its test line wasn't spoken; without this change it had loaded in 18.1 seconds that morning at a similar load. Two tries can't separate the setting from a Mac that was already near the limit, so the load times get counted for a day.
