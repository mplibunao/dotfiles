# Run ledger: ccctl speech names

Request: none · Plan: `oracle-plan-2026-12-28-111643-plan-ccctl-speech-na-2506.md`

This run renames everything that says Kokoro without meaning the Kokoro voice, across the speech module here and `ccctl` in the claude-toolkit repository (`mplibunao/claude-tooling` on GitHub), and installs both changes on the Mac together. The claude-toolkit side keeps its own ledger, `docs/ledgers/2026-12-28-ccctl-speech-names.md` in that repository.

| Item | Outcome | Agent session | Commits |
|------|---------|---------------|---------|
| 1. `ccctl` uses the new speech names (claude-toolkit) | done | pair · Orchestrate 1/2: ccctl speech names | In the claude-toolkit repository, branch `feature/ccctl-tts-names`: `refactor(ccctl): drop Kokoro from the speech daemon's shared names` |
| 2. The speech module and client use the new names | done | engineer · Orchestrate 2/2: dotfiles speech names | `Rename the speech module, its options and its client` |
| 3. Both changes run together on the Mac, and no generic Kokoro name is left | done | orchestrator | `Record the speech rename's switch and live checks` |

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
