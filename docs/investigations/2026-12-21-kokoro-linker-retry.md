# Investigation: Kokoro's Nix build and the linker crash, retried

Evidence from 2026-12-21, on host `m5-mbp`: a MacBook Pro with the Apple M5 chip (`arm64`) on macOS 27.3 (build 26C62).

Kokoro-82M is a small local text-to-speech model. At commit `44184c3`, [`modules/kokoro-tts`](../../modules/kokoro-tts/default.nix) installed a voice worker for it: a Python program that runs the model's ONNX build on onnxruntime for the speech daemon of `ccctl`, a command-line tool in my claude-toolkit repository. In July the Nix linker ended every local link step on this Mac with `Trace/BPT trap: 5`. The crash is recorded in [the Hunk follow-up investigation](2026-07-26-hunk-issue-534-follow-up.md), and nixpkgs issues 540408, 540426 and 540682 report it on macOS 26. It kept the worker turned off, because its Python packages, onnxruntime above all, had to compile and link locally. The module now installs a Qwen3-TTS worker instead ([run ledger](../ledgers/2026-12-23-speech-daemon-and-voice.md)). The probe asked whether that crash still happens.

## Results

| Question | Result |
|---|---|
| Link | A native link ran locally and passed. onnxruntime 1.27.1 was compiled on this Mac, both its libraries linked, and the import check of its Python package ran after them. The build log doesn't show a trap. |
| Worker | `kokoro-worker` built, and it starts. As built, it couldn't synthesize a line, for two reasons in the worker and its model files that have nothing to do with the linker ([The worker](#the-worker)). |
| Daemon | The probe didn't start a daemon. |
| Installed | The probe didn't install or switch anything, and it didn't write a profile or a `result` link. |
| The other three packages | `terminal-notifier` 3.1.0, `starship` 1.27.0 and `whisper-cpp` 1.9.5 came from `cache.nixos.org` as `arm64` binaries, so no local link ran for them. |

The result supports "Kokoro links on this Mac with this locked toolchain". It doesn't say that macOS or cctools fixed the crash. Since July, macOS went from 26 to 27.3 and the locked nixpkgs revision moved, and the probe doesn't show which of the two removed the crash.

## Build provenance

- dotfiles at commit `44184c3`, the head of `main` that day, in a throwaway worktree that has since been removed. The only change was `mp.kokoroTts.enable = true` and `mp.kokoroTts.daemon.enable = false` in [`home/mp/darwin.nix`](../../home/mp/darwin.nix). No input was updated, and no linker setting or overlay changed.
- The primary nixpkgs input, locked at `7687e73`, for all five packages. The older pin `nixpkgs-pre2611` at `456e8a9` wasn't used.
- The linker is the nixpkgs package `ld64` 957.1, wrapped as `cctools-binutils-darwin-1010.6`. `ld -v` from that package prints `ld64-956.6`, and Meson printed `ld64 956.6` for the C, C++ and Fortran linkers.
- One `nix build --no-link --option builders ""` per package, so every build ran on this Mac, in this order: `terminal-notifier`, `starship`, `whisper-cpp`, `kokoro-say`, and `kokoro-worker`. The first three were built as `nixpkgs#<name>` with `--inputs-from` the worktree, which takes them from the primary input and not through the host's overlay that takes them from the older pin. `kokoro-say` and `kokoro-worker` were taken from the host's Home Manager package list.

## The deciding step

`kokoro-worker` built in 37 minutes with exit status 0: 38 derivations built locally and 208 paths fetched. Among the local builds, onnxruntime 1.27.1 is the package that failed in July. Its log, shortened:

```text
onnxruntime> [ 98%] Linking CXX shared library libonnxruntime.dylib
onnxruntime> [ 98%] Built target onnxruntime
onnxruntime> [100%] Linking CXX shared library onnxruntime_pybind11_state.so
onnxruntime> [100%] Built target onnxruntime_pybind11_state
python3.12-onnxruntime> Executing pythonImportsCheckPhase
```

`lz4`, `pillow`, `skia-pathops`, `uharfbuzz`, `soundfile` and `scipy` were compiled and linked locally too. The log of the whole build doesn't contain `Trace/BPT trap` or `SIGTRAP`. `kokoro-say` needed one local build, of its shell wrapper, which passed.

## The worker

- `kokoro-worker --providers` printed `CoreMLExecutionProvider` and `CPUExecutionProvider`. That call doesn't load the model.
- With the module's default CoreML setting, `auto`, the worker exited while it started. onnxruntime 1.27.1's CoreML provider failed on the Kokoro model with `Unable to get shape for output: /Squeeze_output_0`, and it supported only 9 of the model's 2,361 nodes.
- With CoreML off, the worker started, and then every request failed with `Unexpected voice embedding shape: (511, 1, 256)`. The worker accepted voice arrays of one and two dimensions, and the fetched `voices.json` holds three-dimensional ones. A scratch copy of the worker that also picks a row by the line's token count from three-dimensional arrays synthesized all four test sentences.

The raw build logs aren't part of this repository.
