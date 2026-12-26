# Cross-Platform Support

Which platforms the flake supports, where code for one platform belongs, and what continuous integration (CI) checks on Linux and on a macOS runner.

---

## Current Scope

| Platform | System | Status |
|----------|--------|--------|
| macOS (Apple Silicon) | `aarch64-darwin` | The only host in the flake (`m5-mbp`) |
| macOS (Intel) | `x86_64-darwin` | Not supported; needs its own host, and some packages (such as CLIProxyAPI) only fetch Apple Silicon or Linux archives |
| Linux | `x86_64-linux` | Package outputs only: CLIProxyAPI for Linux, and the Mac build of it unpacked on Linux. No Home Manager or NixOS configuration |

[`flake.nix`](../../flake.nix) defines the outputs.

---

## Platform Boundaries

| Location | Purpose | Platform |
|----------|---------|----------|
| `home/mp/common.nix` | Common user settings: user, home directory (`/Users/mp`), state version, session variables | Imported by `darwin.nix` |
| `home/mp/darwin.nix` | macOS entry point; imports `common.nix` and every module | Darwin only |
| `hosts/<hostname>/` | Machine-specific settings, including nix-darwin modules | Per machine |
| `modules/<tool>/` | Home Manager modules, grouped by tool | Used by the Darwin configuration |

[Overview](overview.md#wiring) shows how these connect. `common.nix` sets the home directory to `/Users/mp`, and the flake has no Linux Home Manager entry point, so `darwin.nix` is the only consumer of these settings. No module checks which platform it runs on. Put macOS-only options in `darwin.nix`, a host file, or a macOS-only module.

Homebrew (under `/opt/homebrew`, declared in [`homebrew.nix`](../../hosts/m5-mbp/homebrew.nix)), launchd user services, and [AeroSpace](aerospace.md) exist only on macOS.

---

## Continuous Integration

[`.github/workflows/nix-check.yml`](../../.github/workflows/nix-check.yml) defines the flake check job. It runs on Linux with import from derivation disabled, so evaluation never needs a macOS builder. It runs the shell tests in `tests/` and evaluates the Darwin system. Its `nix flake check --no-build --all-systems` step also evaluates the Linux package outputs without building them. CI doesn't build or activate macOS. Build it on the Mac with `nix-verify` ([command ladder](command-ladder.md)).

[`.github/workflows/secret-scan.yml`](../../.github/workflows/secret-scan.yml) scans with `gitleaks`, a secret scanner. It triggers on every push to `main` and whenever a pull request opens, gets new commits, or reopens, whatever files changed. A pull request scans its own commits, from its base to its head. A push to `main` scans the commits it pushed, from the previous tip to the new one. When the job can't work out a range, such as when the previous tip is missing from the checkout, it scans the whole history instead. Once a week it scans the whole history of `main`. A manual dispatch scans the whole history of the ref it runs on. Both scan everything reachable from that ref, so they catch a commit that an earlier run skipped, as long as the ref still reaches it. Like the `pre-push` hook ([Hooks](docs-and-records.md#hooks)), it uses the default `gitleaks` rules. It reports after a commit is already public, so it can't stop a push. A finding fails the check, and removing the secret from the history and revoking it stay manual. The job times out after 10 minutes, so a full scan that the history has outgrown fails the run. GitHub skips pull requests that have merge conflicts, and pushes and pull requests whose commit message says to skip CI. It runs scheduled workflows only on the default branch. It turns them off in a public repository after 60 days without repository activity, so the weekly scan can stop without a failed run.

The flake check and the secret scan install Determinate Nix at the version the Mac runs, so CI evaluates the flake with the same Nix. [Overview](overview.md#determinate-nix-installation-layer) has the order for upgrading the Mac and CI.

[`.github/workflows/monitor-test.yml`](../../.github/workflows/monitor-test.yml) runs the automated test of the `monitor` command on a macOS runner (`macos-latest`). It triggers on a pull request or a push to `main` that changes `packages/monitor/`, `tests/monitor-modes-test.swift`, or the workflow file, and on a manual dispatch, so other changes don't take a macOS runner. It compiles `packages/monitor/modes.swift` together with the test, using the Swift that comes with the runner's Xcode and no Nix, and runs the test. That code chooses a display mode and names the mode that `status` prints, and it doesn't need a display. The job covers those two and no display reads or changes, which need the real monitor. CI still doesn't build or activate the macOS system. A failed case fails the check. No ruleset or branch protection requires the job, so while no macOS runner is free the job waits in the queue and doesn't block a merge. GitHub's [Actions limits](https://docs.github.com/en/actions/reference/limits) don't set a queue time limit for GitHub-hosted runners, and GitHub cancels any workflow run after 35 days, time in the queue included. Keep the job out of the required checks, because a required check that waits for a runner would block the merge. The [monitor runbook](runbooks/monitor.md#the-automated-test) has the same commands for the Mac.
