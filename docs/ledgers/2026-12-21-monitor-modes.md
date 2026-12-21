# Run ledger: monitor modes

Request: none · Plan: `monitor-modes-2026-12-20.md`

This run adds a `monitor` command for host `m5-mbp`. It switches the external AOC U27G4XM monitor between four modes, `work`, `play`, `watch` and `fps`, by setting HDR and the refresh mode in macOS. `fps` also needs the monitor's own 1920 × 1080 at 320 Hz option.

| Item | Outcome | Agent session | Commits |
|------|---------|---------------|---------|
| 1. Prove each change on the real monitor and record the measurements | partial | pair · Orchestrate 1/4: monitor probes | Record the monitor mode probes on the AOC U27G4XM |
| 2. Write the program and its automated test | done | pair · Orchestrate 2/4: monitor program and test; engineer · Refactor: monitor program | Add the monitor command for the AOC U27G4XM |
| 3. Choose the build path with one Nix build, then install the command | done | pair · Orchestrate 3/4: Nix build and install path | Build and install the monitor command with Nix |
| 4. Run the test in CI on a macOS runner, and document the command | done | pair · Orchestrate 4/4: CI test job and documents | Test the monitor mode choice in CI and document the command |
| 5. Run the probes on FHD 320Hz and record them | done | pair · Orchestrate 5: record the FHD 320Hz probes | Record the monitor probes on FHD 320Hz |

## Run setup

- Decision: the work happens on the branch `feature/monitor-modes` in a linked worktree, and the live checkout stays on `main`. Source: orchestrator judgment. The change touches no file under `scripts/` and no Fish function, which are the files that [the command ladder](../architecture/command-ladder.md#switching-from-a-branch) says can only be tested from the live checkout.
- Decision: the plan's seven work items are grouped into the four items above. Item 3 holds the Nix build and the install on whichever path that build selects. Item 4 holds the CI job, the runbook and the other documents. Source: orchestrator judgment.
- Decision: item 1 writes the investigation report, which the plan lists with the documents, so that the later items read the measurements from the repository. Item 4 adds the result of the Nix build to it. Source: orchestrator judgment.
- Decision: the run goes on without me at the monitor. Nobody looks at the monitor's own menu or presses its buttons, so the probes use software read-backs only, and no DDC/CI write is sent, because the plan allowed one write only while I watched. Source: my request on 2026-12-21.
- Decision: after the probes, I asked for the monitor's button to be replaced from the Mac as well, and allowed a camera view of the monitor from the laptop. That lifted the limit on DDC/CI writes for the search described under item 1. Source: my request on 2026-12-21.

## 1. Prove each change on the real monitor and record the measurements

- Decision: HDR changes go through SkyLight's `SLSDisplaySetHDRModeEnabled`, and the refresh mode through the public `CGConfigureDisplayWithDisplayMode` with a mode found by MonitorPanel's mode number. Source: probe results. Each was the first route the approved plan names, and each passed all eight transitions.
- Decision: the program changes HDR first and the refresh mode second, and waits up to 3 seconds for a read-back, polling every 100 ms. Source: approved plan, confirmed by the probe. The slowest transition took 1,535 ms.
- Decision: `work`, `play` and `watch` ship, because HDR worked with the fixed 160 Hz mode and with the Variable mode. Source: the approved plan's table of probe outcomes.
- Evidence: [the investigation report](../investigations/2026-12-21-monitor-modes.md) holds the eight transitions, the software checks that replaced looks at the monitor, and the full mode list.
- Evidence: after the probes, the same four changes ran once more from the terminal app that will run `monitor`, with a camera view of the monitor, and macOS showed no permission prompt. The display ended at HDR off, mode 152 and Brightness 100.
- Evidence: the agent reviewed the report against the probe output with a RepoPrompt review until only wording nits remained, and fixed those.
- Decision: no refactor loop for this item. It adds one report of measurements and no code. Source: orchestrator judgment.
- Finding: the plan's Background calls mode 149 the fixed twin of mode 152. The probe shows that mode 149 is the Variable mode and mode 152 is the fixed one. The report records what the probe saw.
- Evidence: the search for a Dual Resolution command found none. AOC's G-Menu 3.34.0 has no such command, and a write to each unidentified item that answers on this monitor changed nothing on the display. Every written value was restored. [The report](../investigations/2026-12-21-monitor-modes.md#the-search-for-a-dual-resolution-command) lists each item.
- Decision: `fps` ships in the plan's button form, where the command asks for a press of button 2 when the monitor is on the wrong option. Source: my request on 2026-12-21 that `fps` isn't left out, and the search above. This departs from the approved plan, which ships a mode only after its probes pass.
- Deferred: the probes with the monitor on FHD 320Hz didn't run, because only button 2 selects that option. The path of `fps` that selects 320 Hz is unproven until they do. They ran later the same day, as item 5 records.

## 2. Write the program and its automated test

- Decision: `packages/monitor/modes.swift` holds the choice of one mode from a list, on plain values, and `packages/monitor/main.swift` holds every call into macOS. Source: approved plan.
- Decision: `fps` asks for the one mode that is 1920 × 1080 at 1x, fixed, at 320 Hz. The program takes the monitor to be on FHD 320Hz when the mode list holds a 320 Hz mode. That rule is a guess until someone records the real list, and it lives in one function, `isOnFHD320Hz`. Source: orchestrator judgment. Item 5 recorded the list, and it fits the rule.
- Decision: `status` prints a `mode:` line that names the mode, `none`, or `unavailable`, and the refresh line carries the mode number. Source: agent judgment, from the plan's rule never to name a mode from partial state.
- Decision: the program checks the Dual Resolution option and chooses the mode before it checks HDR support, so a wrong option gives the button instruction first. All of these checks still run before the first change. Source: agent judgment.
- Decision: the program asks CoreGraphics for the HiDPI modes too. Without that option the list has 171 modes and lacks modes 149 and 152. Source: a measurement on this Mac.
- Evidence: `tests/monitor-modes-test.swift` runs 30 cases and all pass. With the Variable check removed 17 cases fail, and with the option check removed 2 fail.
- Evidence: on the real monitor, `status` matched the probe's readings. `play`, `watch` and `work` each reached their state, confirmed in a new process by both HDR read routes and the mode number. A second run of a mode changed nothing. `fps` on UHD 160Hz printed the button instruction, changed nothing and exited with 1. The built-in screen and the AeroSpace window map were the same before and after, and Brightness read 100 after each return from HDR.
- Evidence: an interrupt between the two changes of `work`, run from `play`, left HDR off with Variable refresh. `status` reported that as mode `none`, and the next `work` finished the change.
- Evidence: a camera view of the monitor showed the picture in all three modes. After each change the screen was black for about 4 to 8 seconds first, as [the report](../investigations/2026-12-21-monitor-modes.md#the-screen-during-a-change) describes.
- Evidence: a RepoPrompt review and five follow-up rounds ended in nits. Nine findings were fixed. Two stayed: the read-back poll compares mode numbers across display lookups, which the final check covers with a fresh read; and a failed display list call gets the instruction for a missing desktop session.
- Decision: the refactor loop applied two changes, one helper for both read-back polls and a minimum-rate read for the current mode only. The program's output and exit status for `status`, `play`, `watch`, `work` and `fps` were identical before and after. Source: a RepoPrompt refactor review.
- Decision: the test keeps the full recorded mode list, which the review proposed to trim. The plan has the test copy the recorded list, and the full copy can be checked against the report line by line. Source: approved plan.
- Deferred: three small cleanups from the follow-up review that don't change what the command does: `chooseMode` returning a mode number in place of a whole mode, opening SkyLight once for its three symbols, and one definition for the 3-second limit that the two timeout messages repeat.
- Deferred, each needs a person at the monitor: a run with the AOC detached, a look at the monitor's own menu, the brightness keys after HDR goes off, and the path of `fps` that selects 320 Hz, which item 5 ran later. A display that gets a new ID after a change never happened, so that path is untested as well.

## 3. Choose the build path with one Nix build, then install the command

- Evidence: the one Nix build of the package alone succeeded on the current nixpkgs pin. The compiler was Swift 6.4.2 from the binary cache, the link ran locally with `ld64` 957.1, and no `Trace/BPT trap` appeared. The built binary ran `monitor status`.
- Decision: `monitor` takes the Nix path. `packages/monitor/default.nix` builds it and a tier 2 entry installs it. No build command for Xcode's tools goes into the runbook. Source: the approved plan's table of build outcomes.
- Finding: the `ld` crash that three comments in this repository record didn't happen for this link on macOS 27.3. Those comments are unchanged, because the plan makes them a separate change.
- Decision: the build passes `-target "arm64-apple-macosx$MACOSX_DEPLOYMENT_TARGET"` to `swiftc`. Without it `swiftc` ignored the deployment target, and the binary recorded the building Mac's macOS version as its minimum. Source: a measurement in the build.
- Decision: the package's version is `0.1.0`, and its tier 2 entry starts a new `# Display` group. Source: agent judgment.
- Evidence: the CI steps with import from derivation off, the `m5-mbp` host evaluation, `nix-verify --to 3`, `nixfmt`, `statix` and `deadnix` all passed. `otool -L` lists the Swift runtime under `/usr/lib/swift`, and the built output keeps no reference to another store path.
- Evidence: `nix store diff-closures /run/current-system ./result` printed one line: `monitor: 0.1.0, 0.1.0-fish added, 174.0 KiB`.
- Evidence: a RepoPrompt review of the derivation ended in nits. The refactor review found nothing to restructure and shortened the tier entry's comment.
- Finding: the live system had been switched from `bugfix/launch-agents-survive-reboot`, the branch of pull request 42, which isn't in `main`. A switch from this run's branch alone would have turned three LaunchAgent plists back into Home Manager links without their `wait4path` wrapper. The closure comparison didn't show that, because it lists packages only. A path-by-path comparison of the two system closures did.
- Decision: the switch ran from a local branch, `integration/monitor-modes-switch`, that merges this run's branch into the branch of pull request 42. That branch was never pushed, and this run's pull request holds none of the other branch's commits. Source: orchestrator judgment, following [the command ladder](../architecture/command-ladder.md#level-2-build), which says to stop when a switch would drop work that the live system has.
- Evidence: built from that branch, the system differed from the live one only by the `monitor` package and its Fish completions: the same LaunchAgent plists, the same activation scripts once store hashes are normalized, the same Homebrew file, and a Home Manager dry run with no file in the way and no agent reloaded.
- Decision: I gave my password in the private prompt before the build existed, so the switch could run while I was away. Source: my request on 2026-12-21. The command ladder has the prompt name the built commit, which it could not.
- Evidence (2026-12-21): `darwin-rebuild switch` from that branch exited with 0. In Fish, `type -a monitor` printed one path, in the Home Manager profile. The three LaunchAgents were still regular files with the `wait4path` wrapper and still loaded. The password file was deleted after the command.
- Evidence: with the installed command, `play`, `watch` and `work` each reached their state and exited with 0, a second `work` changed nothing, and `fps` on UHD 160Hz exited with 1 without a change. A camera view showed the picture return after each change. The display ended at HDR off, mode 152 and Brightness 100.
- Evidence (2026-12-21): pull request 42 merged, and this branch merged `main`. Built from this branch, the system has no package difference from the live one, the same three LaunchAgent plists, and a `monitor` binary identical to the installed one. `nix-verify --to 3` passed. The local branch `integration/monitor-modes-switch` is deleted.
- Deferred: the live system was built from that local branch. The next switch from `main`, after this pull request merges, gives the same system from a published commit.

## 4. Run the test in CI on a macOS runner, and document the command

- Decision: `.github/workflows/monitor-test.yml` is a workflow of its own with one job on `macos-latest`. No rule requires the job, and `continue-on-error` stays off. Source: approved plan.
- Decision: a `flake.lock` update that would make Nix compile Swift itself waits until the binary cache has Swift for the new nixpkgs revision. `monitor` doesn't move to a build outside Nix. The plan left this open. Source: orchestrator judgment. It can be reversed in the runbook.
- Decision: no ADR. The plan asked the question only for a build outside Nix, which wasn't needed. Source: [Docs and records](../architecture/docs-and-records.md).
- Evidence: `actionlint` reported nothing for the workflow. Its two commands, run with only the system `PATH`, printed 30 cases and 0 failed. Every link the documents add resolves.
- Evidence: GitHub's "Actions limits" page gives no queue limit for a job on a GitHub-hosted runner and cancels a workflow run after 35 days, so a job that waits for a macOS runner is cancelled at worst and doesn't fail. The repository has one active ruleset on `main`, with no required status checks, and no branch protection.
- Evidence: a RepoPrompt review and five follow-up rounds ended with no findings. A second agent's pass over the runbook led to four fixes to steps a reader couldn't act on.
- Decision: the refactor review led to two cuts of repeated text. The workflow's header and the runbook now point to [Cross-platform](../architecture/cross-platform.md#continuous-integration) for what the CI job covers, and the runbook leaves the command's measured duration to the investigation report. Source: a RepoPrompt refactor review.
- Evidence (2026-12-21): on [pull request 43](https://github.com/mplibunao/dotfiles/pull/43) the three checks passed: the flake check, the secret scan, and the new job on a macOS runner, which took 14 seconds.
- Evidence (2026-12-21): a draft pull request from a throwaway branch added one wrong case to the test. The job failed with `31 cases, 1 failed`, so a real failure shows as a failed check. That pull request is closed and its branch is deleted.
- Deferred: the three comments in this repository about the `ld` crash still describe macOS 26. The plan makes updating them a separate change.
- Deferred: the throwaway probes in `~/.cache/monitor-160hz/` stayed until the probes on FHD 320Hz had run. They were never in the repository, and item 5 deleted them.

## 5. Run the probes on FHD 320Hz and record them

- Evidence (2026-12-21, morning): I pressed button 2 and chose FHD 320Hz. macOS offered a 320 Hz mode and selected it by itself: 1920 × 1080 at 1x, fixed 320 Hz, HDR off. `monitor fps` confirmed both settings and changed nothing. From HDR on at 240 Hz, `monitor fps` turned HDR off and selected 320 Hz. `monitor work` on that option changed nothing and asked for UHD 160Hz. After the press back to UHD 160Hz, macOS restored the earlier resolution, scaling and rate by itself. [The report](../investigations/2026-12-21-monitor-modes.md#dual-resolution-on-fhd-320hz) has the details and the mode list.
- Decision: the program's logic stays as it was. The recorded list confirms the rule in `isOnFHD320Hz`, and only its comment changed. Source: the recorded list.
- Decision: the test's list for FHD 320Hz is now the recorded one, and its `fps` cases use the real mode numbers. Source: approved plan, which has the test copy the recorded lists.
- Evidence: the test runs 30 cases and all pass. With `fps` changed to accept a Variable mode, 3 cases fail.
- Evidence: read scans of every standard code and of both AOC pages, taken on FHD 320Hz, match the scans from UHD 160Hz except for the signal frequency and the usage time. No item reflects Dual Resolution, so button 2 is the only way to switch it.
- Finding: the first switch to FHD 320Hz made the laptop's screen the main display, and AeroSpace moved workspace 1 there. I set "Main display" for the AOC once while on FHD 320Hz, and macOS saved that arrangement. The runbook has the step.
- Evidence: a RepoPrompt review and three follow-up rounds ended with no findings. The refactor review led to one change: the runbook's steps for `fps` now come before the account of the first switch.
- Evidence: the two comment edits give the package a new store path. A Nix build of the final source produced a binary that is identical, byte for byte, to the installed one, so the installed command is the code in this pull request.
- Deferred: a second switch to FHD 320Hz, which would show whether macOS applies the saved arrangement by itself, the time the display takes to return after a press of button 2, and a mode list on UHD 120Hz.

## Decisions from the plan

The plan for this run isn't kept. This section states the decisions it made that the items above don't state.

- Decision: the command is kept in this repository, so that it's version controlled. Source: my decision on 2026-12-20.
- Decision: `work` is HDR off with fixed 160 Hz, for coding. `play` is HDR on with Variable refresh, for games. `watch` is HDR on with fixed 160 Hz, for movies. Source: my decision on 2026-12-20.
- Decision: a fourth mode, `fps`, uses the monitor's 1920 × 1080 at 320 Hz option, with HDR off and a fixed 320 Hz, for fast shooter games. Source: my decision on 2026-12-21.
- Decision: a mode works without the monitor's buttons wherever the monitor allows that. Source: my decision on 2026-12-20. Only the Dual Resolution setting needs a button, as item 5 records.
- Decision: `work` doesn't reset Brightness. The command changes only HDR and the refresh mode, and Brightness stays with the keyboard brightness keys. Source: my decision on 2026-12-20.
- Decision: Local Dimming stays on Medium for every use. It changes only if it starts to bother me. Source: my decision on 2026-12-20.
- Decision: when another display is attached together with the AOC, the command ignores it and changes only the AOC. Source: my decision on 2026-12-21.
- Decision: the program is written in Swift and built into one binary. Nix builds it if that works, and Xcode's tools build it with one documented command if it doesn't. Source: my decision on 2026-12-20. Item 3 records that Nix built it.
- Decision: the monitor's serial number and its EDID, the data block in which a monitor describes itself, never enter this repository or the command's output, because the repository is public. Source: my decision on 2026-12-20.
- Decision: the code that needs no monitor has an automated test. The test runs in CI on a macOS runner, and CI doesn't fail when no macOS runner is free. Source: my decision on 2026-12-21.
- Decision: the program has no lock file, no refusal to run as root, no time limit on a hung system call and no stored record of the display. One person runs it by hand a few times a day, it makes at most two changes, and each run ends with a read-back. Source: the design review of the plan.
- Decision: the command has no keyboard shortcut and no hand-written Fish completion. The commands are short and `--help` lists them. If a shortcut is added later, the command gets a lock in the same change, because a repeating key can start overlapping runs. Source: approved plan.
- Deferred: two indirect routes to Local Dimming are untested. One is a Gamer preset that might store its own Local Dimming value. The other is a separate value that the monitor might keep while HDR is on. They matter only if Local Dimming stops being Medium for every use.
- Evidence (2026-12-21): the direct route to Local Dimming doesn't work. The monitor's capabilities string doesn't list it, and no readable setting followed a change of it in the monitor's menu. AOC's own program uses the item `E2 A0 18` for Local Dimming on other models. A write of Off to that item left the monitor's menu on Medium.

## Parked decisions

- Does `fps` work on the real monitor? Nobody has seen the mode list that macOS reports on FHD 320Hz, so the path that selects 320 Hz has never run. Options: I press button 2, choose FHD 320Hz and run `monitor fps`, or `fps` is removed. Recommendation: try it once, because the command changes nothing when it finds no 320 Hz mode. Blocks: nothing in `work`, `play`, `watch` or `status`. Answer (2026-12-21): I pressed button 2 and `monitor fps` works, as item 5 records. `fps` stays.
