# Run ledger: monitor modes

Request: none · Plan: `monitor-modes-2026-12-20.md`

This run adds a `monitor` command for host `m5-mbp`. It switches the external AOC U27G4XM monitor between four modes, `work`, `play`, `watch` and `fps`, by setting HDR and the refresh mode in macOS. `fps` also needs the monitor's own 1920 × 1080 at 320 Hz option.

| Item | Outcome | Agent session | Commits |
|------|---------|---------------|---------|
| 1. Prove each change on the real monitor and record the measurements | partial | pair · Orchestrate 1/4: monitor probes | Record the monitor mode probes on the AOC U27G4XM |
| 2. Write the program and its automated test | pending | | |
| 3. Choose the build path with one Nix build, then install the command | pending | | |
| 4. Run the test in CI on a macOS runner, and document the command | pending | | |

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
- Deferred: the probes with the monitor on FHD 320Hz didn't run, because only button 2 selects that option. The path of `fps` that selects 320 Hz is unproven until they do.

## Parked decisions

- Does `fps` work on the real monitor? Nobody has seen the mode list that macOS reports on FHD 320Hz, so the path that selects 320 Hz has never run. Options: I press button 2, choose FHD 320Hz and run `monitor fps`, or `fps` is removed. Recommendation: try it once, because the command changes nothing when it finds no 320 Hz mode. Blocks: nothing in `work`, `play`, `watch` or `status`.
