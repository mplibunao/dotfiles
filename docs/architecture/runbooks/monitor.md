# Monitor modes

The `monitor` command switches my external monitor, an AOC U27G4XM, between four display modes by changing two settings in macOS: HDR and the refresh mode. HDR (high dynamic range) is an output mode that macOS turns on or off for each display. The refresh mode is either a fixed rate or Variable, where the monitor follows the frame rate of a game up to the mode's highest rate. The program's source is in [`packages/monitor/`](../../../packages/monitor/), and [the investigation report](../../investigations/2026-12-21-monitor-modes.md) records the measurements behind it.

## Setup

- Host `m5-mbp` on macOS 27.3, the version that the probes and checks ran on.
- The AOC U27G4XM connected over DisplayPort.
- The monitor's Dual Resolution setting on UHD 160Hz for `work`, `play` and `watch`, or on FHD 320Hz for `fps`, as [Dual Resolution and `fps`](#dual-resolution-and-fps) describes.
- A terminal in the logged-in desktop session. When the command can't see any display, it says to run there.

The command acts only on the one display named `U27G4XM` that isn't built in and isn't mirrored. It leaves the laptop's screen and any other display alone. A second display named `U27G4XM` stops it.

Nix builds the command from `packages/monitor/default.nix`, and an entry in `home/mp/package-tiers/tier2.nix` installs it. A change under `packages/monitor/` reaches the installed command only through a build and an approved switch, as the [command ladder](../command-ladder.md) describes. After a switch, `type -a monitor` in Fish prints one path, `/etc/profiles/per-user/mp/bin/monitor`.

## The modes

| Command | HDR | Refresh mode | Resolution | Dual Resolution option | For |
|---|---|---|---|---|---|
| `monitor work` | off | fixed 160 Hz | kept | UHD 160Hz | coding |
| `monitor play` | on | Variable, up to 160 Hz | kept | UHD 160Hz | games |
| `monitor watch` | on | fixed 160 Hz | kept | UHD 160Hz | movies |
| `monitor fps` | off | fixed 320 Hz | 1920 × 1080 at 1x | FHD 320Hz | fast shooter games |

"Kept" means that the mode keeps the current resolution and scaling and selects its refresh mode at them. A mode never falls back to another rate or another scaling. When the mode list that macOS reports at the start has no mode that fits, at the current resolution or, for `fps`, at 1920 × 1080 at 1x, the command says so and exits with 1 before its first change. A mode that's already in effect doesn't change anything and exits with 0.

`monitor status` prints the current state and doesn't change anything. `monitor --help` lists the modes. The exit status is 0 on success, 1 when the monitor is missing or a step fails, and 2 for invalid usage.

## During a change

The command changes HDR first and the refresh mode second, and it prints a line before each change. After each change the screen goes black for about 4 to 8 seconds, and then the picture comes back. The command returns sooner than that, so it reports success while the screen is still black. Wait for the picture before you decide that a change failed. [The screen during a change](../../investigations/2026-12-21-monitor-modes.md#the-screen-during-a-change) has the measurements.

A finished mode prints the same fields as `status`, read after the change.

## What `status` prints

```text
display:    U27G4XM
resolution: looks like 1920 x 1080, 3840 x 2160 pixels
HDR:        off
refresh:    fixed 160 Hz, mode number 152
mode:       work
```

- `resolution` gives the size the desktop looks like, then the size in pixels.
- `refresh` is `fixed <rate> Hz`, or `variable, <lowest> to <highest> Hz` for a Variable mode (`variable up to <highest> Hz` when MonitorPanel doesn't report the lowest rate), followed by the number that macOS gives the mode. For `play` it reads `variable, 48 to 160 Hz`: every Variable mode in the recorded list for UHD 160Hz reports 48 Hz as its lowest rate. [The report's mode list](../../investigations/2026-12-21-monitor-modes.md#mode-list-on-uhd-160hz) shows every mode number on UHD 160Hz.
- `mode` names the mode whose settings all match. It's `none` when no mode matches, such as HDR off with Variable refresh, and `unavailable` when HDR or the refresh mode couldn't be read.

When the command can't find the monitor, it prints only an error and exits with 1. When it finds the monitor but can't read a field, that field prints `unavailable`, an error says why, and the command exits with 1. The output names the display by its model only, never by a serial number or a display UUID, so it's safe to paste into this public repository.

## Partial changes and recovery

The command stops at the first step that fails and names the step. When it stopped before its first change, it says that nothing was changed. Otherwise it lists what it confirmed, puts a change that it sent but couldn't confirm on an `unknown:` line, and names any setting that the final check read with the wrong value. Then it says what to run next. It doesn't repeat or undo a change. Ctrl-C stops it and keeps the changes already made. A run from `play` to `work` that stops between its two changes leaves HDR off with Variable refresh, which `status` reports as mode `none`.

To recover:

1. Wait for the picture to come back, then run `monitor status`.
2. Run the mode you wanted again. It changes only what still differs.
3. If the mode keeps failing, set HDR and the refresh rate in System Settings > Displays to the values that [the modes table](#the-modes) gives for that mode. For `fps`, also set the resolution to 1920 × 1080 at 1x, with the monitor on FHD 320Hz. For the other modes, if Displays doesn't offer 160 Hz at the current resolution, check that the monitor is on UHD 160Hz and choose a resolution that offers it first. Mine is `looks like 1920 x 1080, 3840 x 2160 pixels`.

## Dual Resolution and `fps`

Dual Resolution is a setting inside the monitor that trades resolution for speed. AOC's manual gives it three options: UHD 120Hz, UHD 160Hz, and FHD 320Hz. UHD 160Hz gives 3840 × 2160 at up to 160 Hz, and FHD 320Hz gives 1920 × 1080 at 320 Hz. Button 2 on the monitor switches the option, and the monitor's Game Setting menu has the same setting. The Mac can't switch it: [the search for a command](../../investigations/2026-12-21-monitor-modes.md#the-search-for-a-dual-resolution-command) found none. `work`, `play` and `watch` need UHD 160Hz and `fps` needs FHD 320Hz, so a change between the two groups takes a press of button 2.

The command doesn't read the option from the monitor. It infers the option from the mode list that macOS reports: a 320 Hz mode in the list means FHD 320Hz, and no 320 Hz mode means a UHD option. The lists recorded on [UHD 160Hz](../../investigations/2026-12-21-monitor-modes.md#mode-list-on-uhd-160hz) and [FHD 320Hz](../../investigations/2026-12-21-monitor-modes.md#mode-list-on-fhd-320hz) fit that rule. No list has been recorded on UHD 120Hz. When the list read at the start shows the monitor on the wrong option, a mode exits with 1 before its first change and says which option to choose with button 2. Choose that option and run the same mode again.

To switch to `fps`:

1. Press button 2 and choose FHD 320Hz.
2. If the windows move to the laptop's screen, open System Settings > Displays while the monitor is still on FHD 320Hz, select the AOC, and set "Use as" to "Main display".
3. Run `monitor fps`. It confirms HDR off and the fixed 320 Hz mode at 1920 × 1080 at 1x, and it changes only what differs.

To switch back:

1. Press button 2 and choose UHD 160Hz.
2. Run `monitor status`. The modes keep the resolution that macOS reports, so if it differs from the one before the switch, choose the earlier one again in System Settings > Displays.
3. Run `monitor work` or the mode you want.

On my first switch each way, macOS selected the right resolution, refresh mode and HDR state by itself, so `fps` and `work` had nothing to change. That first switch to FHD 320Hz also made the laptop's screen the main display. AeroSpace assigns workspace 1 to the main monitor, in the `[workspace-to-monitor-force-assignment]` table of [`modules/aerospace/aerospace.toml`](../../../modules/aerospace/aerospace.toml), so the windows moved there. I set "Main display" once, and macOS saved a display arrangement with the AOC as the main display at 320 Hz. I haven't seen a second switch to FHD 320Hz yet, so I don't know whether macOS applies that arrangement by itself. [Dual Resolution on FHD 320Hz](../../investigations/2026-12-21-monitor-modes.md#dual-resolution-on-fhd-320hz) in the report has what happened on those switches.

## Brightness and Local Dimming

The command changes HDR and the refresh mode in macOS, and `fps` also changes the resolution. It sends nothing to the monitor over DDC/CI, the channel on the display cable through which a computer reads and writes the monitor's own settings.

- Brightness stays with the keyboard brightness keys, which MonitorControl sends to the monitor. AOC's manual says that the monitor locks Brightness while HDR is on, so the keys can't change it then. In the probes, Brightness read the same after HDR went off as before HDR went on. Nobody has pressed the keys while HDR was on or right after it went off.
- The command doesn't control Local Dimming. I keep it on Medium in the monitor's own menu. Whether the monitor keeps a separate Local Dimming value while HDR is on hasn't been checked.

## After a macOS update

The command uses two private macOS frameworks: SkyLight to turn HDR on and off, and MonitorPanel to tell Variable modes from fixed ones. An update can remove or change either one. Before the first change, the command checks that every function, class and method it needs is there. If one is missing, the command stops at `check macOS support` with nothing changed. The check finds only missing functions. A function that still exists but behaves differently can make a read-back fail or make the command crash.

After each macOS update:

1. Run `monitor status` and compare it with System Settings > Displays.
2. Run `monitor play`, `monitor watch` and `monitor work`, with `monitor status` after each.
3. If a step fails, keep the error output. [Probe calls and checks](../../investigations/2026-12-21-monitor-modes.md#probe-calls-and-checks) describes each call the command depends on and how it was checked.

## The automated test

The choice of a mode, in `packages/monitor/modes.swift`, doesn't need a display and has an automated test, [`tests/monitor-modes-test.swift`](../../../tests/monitor-modes-test.swift). Its mode lists are copied from the report's lists for [UHD 160Hz](../../investigations/2026-12-21-monitor-modes.md#mode-list-on-uhd-160hz) and [FHD 320Hz](../../investigations/2026-12-21-monitor-modes.md#mode-list-on-fhd-320hz). Run it from the repository root with Xcode's tools, which Nix doesn't manage:

```sh
xcrun swiftc packages/monitor/modes.swift tests/monitor-modes-test.swift -o /tmp/monitor-modes-test && /tmp/monitor-modes-test
```

The `&&` runs the test only when the compile succeeds, so a failed compile can't run an older binary left in `/tmp`. It prints each failed case and a count of cases, and it exits with 1 when a case fails. The test covers the choice of a mode and the mode name that `status` prints. The display reads and changes in `packages/monitor/main.swift` need the monitor: after a change there, run `monitor status` and each mode on it.

CI runs the same compile and test on a macOS runner. [Cross-platform](../cross-platform.md#continuous-integration) says when it runs and what it covers.

## Swift and `flake.lock` updates

Nix builds `monitor` with the Swift compiler from nixpkgs, which normally comes from the binary cache. The compiler is a build input and isn't installed. A `flake.lock` update ([Update workflow](../operations.md#update-workflow)) that moves nixpkgs can move Swift to a version the cache doesn't have yet. Nix then compiles Swift itself: the derivations it says it will build include one named `swift-<version>`. If that happens, stop the build and hold the update until the binary cache has Swift for the new nixpkgs revision. To check without building, run `nix build --dry-run --no-link .#darwinConfigurations.m5-mbp.system` from the update's checkout. Once its list of derivations that will be built no longer includes `swift-<version>`, the update can go ahead. Don't move `monitor` to a build outside Nix to get around the wait.
