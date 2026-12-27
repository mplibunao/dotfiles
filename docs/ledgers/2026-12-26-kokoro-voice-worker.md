# Run ledger: Kokoro voice worker

Request: the dotfiles part of a follow-up in the claude-toolkit repository, which makes Kokoro a second voice model that the `ccctl` speech daemon can choose · Plan: none in this repository. The item states the decisions it starts from.

The run packages the Kokoro voice model and a worker for it with Nix, next to the Qwen3-TTS worker. One switch then installs both workers, and `ccctl` chooses between them.

| Item | Outcome | Agent session | Commits |
|------|---------|---------------|---------|
| 1. The Kokoro voice worker and its model are Nix packages | done | pair · Kokoro worker review | `Package the Kokoro voice worker and its model with Nix`, `Describe the voice choice in the module's comments` |

## Run decisions

- Decision: the `sudo` password for the switch was asked through a private prompt on the day of the switch and checked at once. Source: user, and `docs/architecture/command-ladder.md`, level 4.
- Decision: the switch waited until the pull request `Update OpenCode, CLIProxyAPI, and gh` (#41) was merged and this branch contained it. The live system ran the branch of that pull request, so a switch from this branch alone would have downgraded `cli-proxy-api`, `gh` and `opencode`. Source: orchestrator judgment.

## 1. The Kokoro voice worker and its model are Nix packages

- Decision: one switch installs both voice models, and `ccctl` chooses the voice. Source: user.
- Decision: Kokoro runs through `audio.cpp`, and Qwen3-TTS stays on `mlx-audio`. Kokoro is the second model because it needs less memory, and a measurement on this Mac gave a peak of 0.9 to 1.1 GB through `audio.cpp` against 2.5 to 3.0 GB through `mlx-audio`. A `whisper.cpp` round trip found the speech of both equally clear. Source: orchestrator judgment, from that measurement.
- Decision: `packages/audio-cpp` installs the macOS library from the release `t3-2026.12.19-signed` of `pingdotgg/audio.cpp`, which is T3 Code's build with eSpeak linked in. nixpkgs has no package for it. The package copies the library unchanged, because stripping it would break its code signature. It unpacks the eSpeak data at build time, so the library doesn't unpack it into `~/.cache` at run time. Source: implementing agent.
- Decision: the model is its own package, `packages/kokoro-tts-model`: the 8-bit file `kokoro-82m-q8_0.gguf` from `audio-cpp/audio.cpp-gguf` on Hugging Face, at one pinned revision. Source: implementing agent.
- Decision: `modules/kokoro-tts/kokoro-tts-worker.py` uses only Python's standard library and calls the library's C interface through `ctypes`. It speaks the Qwen worker's protocol: one ready line, then one JSON line for each request and one answer line, with a mono 24 kHz WAV file for each line of speech. It offers the model's 28 English voices, and `af_heart` is the default. A `rate_wpm` of 175 is the model's normal speed. Source: implementing agent, following the Qwen worker.
- Decision: the commands are `qwen-tts-worker` and `kokoro-tts-worker`, and the speech daemon's job gets `CCCTL_TTS_QWEN_WORKER_BIN` and `CCCTL_TTS_KOKORO_WORKER_BIN`. The old command `kokoro-worker` and the old variable `CCCTL_KOKORO_WORKER_BIN` stay and mean the Qwen worker, because the installed `ccctl` knows only those. Source: orchestrator judgment.
- Decision: a refactor review found five cleanups, all applied and none a change of behavior: what the comments say about the installed `ccctl`, disk sizes stated once in `docs/architecture/storage.md`, the comment on the network variables, `itertools.pairwise` in the unpacker, and one place that lowercases the voice name. A second pass found nothing. Source: refactor review findings.
- Evidence: `nix flake check --no-build --all-systems` passes, the host evaluates, `darwin-rebuild build` succeeds, and the level 3 dry run passes. `qwen-tts-worker` and `kokoro-worker` are byte-identical to the live `kokoro-worker`.
- Evidence: the built `kokoro-tts-worker`, run from the store with network access denied, wrote one ready line and one answer for each of six requests. All 28 voices gave a mono 24 kHz WAV file, also with the voice name in mixed case. An unknown voice got `ok: false`, and the next request worked. The worker exited with code 0 when standard input closed. It was ready 0.4 to 2.9 seconds after its start, and 9.5 seconds after the first start. No file was played.
- Evidence: the worker's memory, as the macOS footprint, peaked at 1,049 MB.
- Evidence: the system closure grows by 0.24 GiB over the build with Qwen3-TTS alone.
- Evidence: a scratch build of this branch together with the branch of #41 removes and downgrades nothing against the live system, and adds only the worker packages. The two branches change no file in common.
- Deferred: remove the command `kokoro-worker` and the variable `CCCTL_KOKORO_WORKER_BIN`, and rename `kokoro-worker.py`. A build of `ccctl` from the `main` branch of the claude-toolkit repository needs the old variable until that repository's pull request for the Kokoro voice, #170, is merged.

## The switch

- Evidence: one switch ran from this branch on 2026-12-27, at the merge of `main` into it, after #41 had merged. The checks [before switching](../architecture/command-ladder.md#before-switching) passed on that commit: the flake check, the build, the Home Manager dry run of level 3, and the format and lint run of level 1. The comparison with the live system added `audio-cpp`, the Kokoro model and the worker packages, and it removed or downgraded nothing.
- Evidence, after the switch: `qwen-tts-worker`, `kokoro-tts-worker`, `kokoro-worker` and `kokoro-say` are on the `PATH`. The speech daemon's job has `CCCTL_TTS_QWEN_WORKER_BIN`, `CCCTL_TTS_KOKORO_WORKER_BIN` and `CCCTL_KOKORO_WORKER_BIN`, and launchd started the daemon again. The local CLI proxy kept answering requests.
- Evidence, with a `ccctl` build that reads the two new variables, installed from pull request #170 of the claude-toolkit repository before its merge: `ccctl doctor` found both workers. With Kokoro chosen, the daemon started the Kokoro worker in 0.75 seconds and played a line through the speakers, and the worker held 792 MB. A line that asked for Qwen played next. In samples every half second the Kokoro worker was gone before the Qwen worker ran, and the Qwen worker was ready after 4.3 seconds.
- Not verified: the daemon starting a worker after a login or a restart of the Mac.
- Decision: the password file was deleted after this switch. A rollback would ask for the password again. Source: `docs/architecture/command-ladder.md`, level 4.
- Decision: two comments in `modules/kokoro-tts/default.nix` were corrected after the switch, because they described the `ccctl` build that the switch replaced. The system derivation is the same with and without that edit, so the live system matches the branch. Source: orchestrator judgment.
