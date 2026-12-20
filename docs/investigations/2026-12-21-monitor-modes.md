# Investigation: monitor modes on the AOC U27G4XM

Evidence from 2026-12-21, on host `m5-mbp`: a MacBook Pro with the Apple M5 chip on macOS 27.3 (build 26C62), with the AOC U27G4XM connected over DisplayPort, which the monitor reports as its input. macOS offered 3840 × 2160 at up to 160 Hz, which fits the monitor's Dual Resolution option UHD 160Hz. MonitorControl 4.4.0 was running. During the night's probes, nobody was at the monitor. In the morning, I switched the monitor to FHD 320Hz and back with its button while a probe read, as [Dual Resolution on FHD 320Hz](#dual-resolution-on-fhd-320hz) describes. The checks in this report are software readings, except for one camera view of the screen, described under [The screen during a change](#the-screen-during-a-change). [Not checked](#not-checked) lists the checks that need a person.

The report records what the `monitor` command can rely on: which calls change HDR and the refresh mode, how long each change takes, and the mode list that macOS reports. HDR (high dynamic range) is an output mode that macOS turns on or off for each display. The refresh mode is either a fixed rate or Variable, where the rate follows the content between a minimum and a maximum. Dual Resolution is a setting inside the monitor, with three options in AOC's manual: UHD 120Hz, UHD 160Hz and FHD 320Hz. DDC/CI is the channel over the display cable through which a computer reads and writes settings inside the monitor. A VCP code is the number of a standard monitor setting on that channel, such as `10` for Brightness, and AOC's own settings use a three-byte address such as `F8 E1 52`. SkyLight and MonitorPanel are private macOS frameworks, and CoreGraphics is the public macOS display API.

## Results

| Question | Result |
|---|---|
| HDR route | SkyLight's `SLSDisplaySetHDRModeEnabled(display, 1 or 0)`. It turned HDR on and off with the fixed 160 Hz mode and with the Variable mode, and returned 0 each time. The probe didn't call MonitorPanel's `setPreferHDRModes:`, because SkyLight passed. |
| Refresh mode route | The public `CGConfigureDisplayWithDisplayMode` between `CGBeginDisplayConfiguration` and `CGCompleteDisplayConfiguration(.permanently)`, with the mode found by MonitorPanel's `modeNumber`. It selected the Variable mode and the fixed 160 Hz mode, with HDR on and with HDR off. The probe didn't call the private `CGSConfigureDisplayMode`, because the public call passed. |
| Order | HDR first, then the refresh mode. In these transitions HDR worked with both refresh modes, an HDR change didn't change the mode number, and the mode list was the same with HDR on and off, so the order didn't change the result. |
| Read-back time limit and polling interval | The `monitor` program keeps its starting values: 3 seconds and 100 ms, counted from the moment the setter returns. The probe itself polled every 20 ms. In all eight transitions, the window server's last reconfiguration callback for the AOC came before the setter returned, and the first read after the return already showed the new value. The slowest transition took 1,535 ms from the start of the call to that read. |
| Modes that ship | All four: `work`, `play` and `watch`, because HDR works with the fixed 160 Hz mode and with the Variable mode, and `fps`, because it passed on FHD 320Hz. |
| `fps` | `fps` sets HDR off and a fixed 320 Hz at 1920 × 1080 at 1x. The Mac can't switch Dual Resolution: [the search for a command](#the-search-for-a-dual-resolution-command) found none, so `fps` needs button 2 on the monitor. On FHD 320Hz, macOS selected that mode with HDR off by itself, and `monitor fps` confirmed it and changed nothing. From HDR on at a fixed 240 Hz, `monitor fps` turned HDR off and selected the 320 Hz mode. [Dual Resolution on FHD 320Hz](#dual-resolution-on-fhd-320hz) has the probes. |

## Probe calls and checks

The probe is a throwaway Swift program outside the repository, built with `xcrun swiftc` (Xcode's Swift 6.4.4). It calls macOS the way the `monitor` program will:

- **Display lookup.** `CGGetOnlineDisplayList`, joined to `NSScreen.screens` through each screen's `NSScreenNumber`. The lookup takes the one display that isn't built in, isn't in a mirror set, and has the `localizedName` `U27G4XM`. It returned CoreGraphics display ID 2 at every read.
- **HDR.** `SLSDisplaySupportsHDRMode`, `SLSDisplayIsHDRModeEnabled` and `SLSDisplaySetHDRModeEnabled`, loaded from SkyLight with `dlsym` and called through C function types. The second read route is `hasHDRModes` and `preferHDRModes` on the `MPDisplay` of a new `MPDisplayMgr`, called through `method(for:)` and C function types after a `responds(to:)` check. On macOS 27.3, MonitorPanel has every selector the `monitor` program needs, and `setPreferHDRModes:` takes a `BOOL`.
- **Modes.** `CGDisplayCopyAllDisplayModes` with `kCGDisplayShowDuplicateLowResolutionModes`, joined to `MPDisplay.allModes` where `ioDisplayModeID` equals `modeNumber`. For every mode number in both lists, the logical and pixel sizes agree.
- **Reads after a change.** SkyLight and the current CoreGraphics mode every 20 ms. The logged reads of these took at most 1 ms each. MonitorPanel once, after 3 seconds in which no sample showed the old value. A full read, which is the lookup plus SkyLight, CoreGraphics and MonitorPanel, took about 187 to 418 ms in this run. A CoreGraphics reconfiguration callback recorded when the window server reconfigured each display.
- **Checks in a new process.** After each change, a separate process read everything again, so a value cached inside the probe couldn't hide a change.

These checks replaced the looks at System Settings and at the monitor. Each one reads something other than the getter under test:

- **AppKit.** `NSScreen.maximumPotentialExtendedDynamicRangeColorComponentValue`, the potential EDR (extended dynamic range) value, says how far above standard white the display can show. For the AOC it read 1.000 with HDR off and 12.608 with HDR on.
- **The monitor's HDR item.** AOC item `F8 E1 52`, read over DDC/CI, was 0 of 3 with HDR off and 4 of 7 with HDR on. AOC's manual says that the monitor replaces its HDR Mode setting with an HDR setting that has more options while it receives an HDR signal. The item's range and value follow the HDR state the way that description predicts, so the read corroborates that the monitor received an HDR signal.
- **`system_profiler SPDisplaysDataType`.** Its Resolution and "UI Looks like" lines were the same in all four states ("UI Looks like: 1920 x 1080 @ 160.00Hz"), so they show neither HDR nor Variable refresh.
- **The monitor's frequency readings.** VCP `AE` (vertical frequency) read 161.14 Hz and VCP `AC` (horizontal frequency) read 352.9 kHz in all four states. They fit a 3840 × 2160 signal at about 160 Hz and don't tell the Variable mode from the fixed one.

Two macOS readings confirmed the Variable mode: the CoreGraphics current mode number and MonitorPanel's current mode. No reading from the monitor told it apart: the frequency readings, and every DDC/CI item that answered in both scans, were the same with the fixed and the Variable mode.

## Baseline and end state

A read in a new process before the first change and after the last change gave the same values:

- HDR off by SkyLight and by MonitorPanel. HDR supported: `SLSDisplaySupportsHDRMode` 1 and `hasHDRModes` 1.
- Mode 152: looks like 1920 × 1080, 3840 × 2160 pixels (HiDPI at 2x), fixed 160 Hz. It's the display's default mode.
- AppKit's potential EDR value 1.000.
- Brightness (VCP `10`) 100 of 100, and item `F8 E1 52` 0 of 3.
- AeroSpace: workspace 1 on `U27G4XM` with 8 windows, workspace 2 on the built-in display, and `U27G4XM` the main monitor.

Other DDC/CI readings at the baseline: Contrast 50 of 100, color preset (`14`) 6, game mode preset (`DC`) 0, input (`60`) DisplayPort, Overdrive 0 of 4, DCR 0 of 1, Eco Adjustment 0 of 7, Game Color 10 of 20, LowBlue Mode 0 of 4, Gamma 0 of 4, `E2 A0 06` 3 of 3, and Color Space (`E2 A0 20`) 0 of 2. The capabilities string was byte for byte the one saved on 2026-12-20. The full read scans matched the scans saved on 2026-12-20 except for VCP `AE` (160.41 Hz then, 161.14 Hz now), VCP `C0` (usage time) and the AOC items with no identified setting, described under [DDC/CI](#ddcci).

## Single-setting transitions

`work` is HDR off with fixed 160 Hz, `watch` is HDR on with fixed 160 Hz, and `play` is HDR on with Variable. HDR off with Variable is a fourth state, which no mode uses. The probe started at `work`, ran each single-setting transition between these states once, and ended at `work`. Each time runs from the start of the call.

| # | From → to | Change | Call returned | First read showing the new value | AOC reconfiguration |
|---|---|---|---|---|---|
| 1 | `work` → `watch` | HDR on | 1,534 ms | 1,535 ms | 1,325 to 1,519 ms |
| 2 | `watch` → `play` | Variable, mode 149 | 1,165 ms | 1,166 ms | 1,132 to 1,149 ms |
| 3 | `play` → no mode | HDR off | 1,294 ms | 1,295 ms | 1,089 to 1,286 ms |
| 4 | no mode → `work` | fixed 160 Hz, mode 152 | 1,136 ms | 1,136 ms | 1,116 to 1,134 ms |
| 5 | `work` → no mode | Variable, mode 149 | 1,138 ms | 1,138 ms | 1,127 to 1,136 ms |
| 6 | no mode → `play` | HDR on | 1,303 ms | 1,303 ms | 1,097 to 1,269 ms |
| 7 | `play` → `watch` | fixed 160 Hz, mode 152 | 1,146 ms | 1,146 ms | 1,073 to 1,126 ms |
| 8 | `watch` → `work` | HDR off | 1,256 ms | 1,257 ms | 1,172 to 1,232 ms |

In every transition:

- No sample in 3 seconds of polling every 20 ms showed the old value again, MonitorPanel agreed at the end, and a new process agreed after the probe had exited. Both changes were still in effect when checked from a new process.
- Every sample found the display in the online list as ID 2. Because the ID never changed, the run didn't test the program's lookup against a new ID, so it didn't show whether `NSScreen.screens` updates inside a process that has no `NSApplication`.
- An HDR change didn't change the mode number, and a mode change didn't change HDR.
- The reconfiguration callback also fired for the built-in display (ID 1), which no call targeted. Its mode and HDR state weren't read.
- In the current geometry there was exactly one candidate for each refresh mode, with HDR on and off: mode 149 for Variable and mode 152 for fixed 160 Hz.

## Brightness and AeroSpace

- **Brightness.** VCP `10` read 100 of 100 before HDR, while HDR was on, and after each return from HDR (transitions 3 and 8). MonitorControl's `startupAction` preference is unset. In MonitorControl's source, `doNothing` is value 0, and the comment on the preference describes the other values as reading or writing the monitor at startup. Nobody pressed the brightness keys, which make MonitorControl write Brightness.
- **AeroSpace.** After each of the eight transitions, the monitors, the workspaces on each monitor and the window count matched the baseline.

## The screen during a change

During the probes nobody watched the screen. Later the same night, the laptop's camera filmed the monitor while the built `monitor` program ran `play`, `watch` and `work` in turn. The film has one frame every half second, and I looked at one frame in four, so each time below is accurate to about 2 seconds.

- After each of the three commands the screen was black for about 4 to 8 seconds, and then the picture came back. That covers a change of HDR and a change of the refresh mode.
- Each command returned after 2 to 4 seconds. So the command reports success while the screen is still black, and the picture follows a few seconds later.
- With HDR on, the desktop looked paler in the camera picture. With HDR off it looked as it did before.

The DDC/CI reads that didn't answer right after two of the transitions, described below, fall inside this black period.

## DDC/CI

- The probes in the sections above sent the monitor only reads: Get VCP feature requests and capabilities requests. They went through a copy of the scratch tool `ddctool.m` with its write command removed. The only writes of the day came later, in [the search for a Dual Resolution command](#the-search-for-a-dual-resolution-command).
- Full scans read standard codes `00` to `FF` and items `00` to `FF` of the AOC pages `F8 E1` and `E2 A0`. The scans at fixed 160 Hz with HDR off and with HDR on differ only in `F8 E1 52`, which changes with HDR, and in the two items read right after it, which have no identified setting. The two scans with HDR on, at fixed 160 Hz and with the Variable mode, differ only in 26 items that didn't answer in the Variable scan. No item that answered in both changed.
- Many AOC items match no known setting and look unsupported, yet they answer. Their current value doesn't behave like a setting's value. Across one block of these items the value was 3 on 2026-12-20 and 0 on 2026-12-21, while the named settings read the same on both days. The two items read right after `F8 E1 52` showed 4 once `F8 E1 52` changed to 4. Most of them report a maximum in the thousands or tens of thousands, such as 65285, where the named AOC items report maxima from 1 to 20. `F8 E1 5B` and `F8 E1 A3` report 5. A difference in one of these items between two readings is weak evidence, and the maximum alone doesn't single them out.
- In the checks right after transitions 6 and 7, reads of VCP `10` and `AE` didn't answer within four tries, while `AC` in the same check and `F8 E1 52` right after it did answer. The same reads answered when repeated 6 seconds (after transition 6) and 7 seconds (after transition 7) after the check began. After the other six transitions, these reads answered in the check itself. In the scan with the Variable mode, which tries each item twice, 26 AOC items didn't answer. One of them, `F8 E1 22`, reads 0 of 1 like a real item and answered on three retries. The other 25 report maxima between 1,541 and 64,261.

## Not checked

Nobody made these looks, because each one needs a person at the monitor:

- **The monitor's HDR indication** (the HDR line of the Information page): not checked: needs a person at the monitor. The software readings above (AOC item `F8 E1 52` and AppKit's EDR value) agree with the requested HDR state.
- **The monitor's signal information** (the Resolution and Sync lines of the Information page): not checked: needs a person at the monitor. VCP `AE` and `AC` give the signal's frequencies but don't show Adaptive-Sync.
- **Local Dimming** (Picture menu): not checked: needs a person at the monitor. Scans on 2026-12-20, taken with Local Dimming on Medium and then on Strong, read the same, so no DDC/CI item is known to reflect it.
- During the night's probes, nobody looked at System Settings > Displays. `system_profiler`, AppKit and the second read route replaced that look.

## Dual Resolution on FHD 320Hz

In the morning, I pressed button 2 to switch the monitor to FHD 320Hz, and later pressed it again to switch back to UHD 160Hz. A probe read the display on each option, and the `monitor` command ran on both. Over DDC/CI the probe sent only reads.

With the monitor on FHD 320Hz:

- **The display.** It kept the name `U27G4XM` and CoreGraphics display ID 2. The vendor, model and serial numbers that CoreGraphics reports were the same as on UHD 160Hz.
- **The mode macOS selected.** macOS selected mode 95 by itself: 1920 × 1080 at 1x, which isn't HiDPI, at a fixed 320 Hz, with HDR off. Mode 95 is the display's default mode on this option.
- **HDR support.** HDR stayed supported: `SLSDisplaySupportsHDRMode` 1 and `hasHDRModes` 1.
- **The mode list.** MonitorPanel listed 247 mode numbers and CoreGraphics 183. At 1920 × 1080 at 1x the list has fixed 320 Hz mode 95, Variable mode 94 with a highest rate of 320 Hz, and the fixed modes 96 at 240 Hz, 97 at 120 Hz, 98 at 60 Hz and 99 at 50 Hz. [Mode list on FHD 320Hz](#mode-list-on-fhd-320hz) has the whole list.
- **`status` and `fps` on the mode macOS selected.** `monitor status` printed `fixed 320 Hz, mode number 95` and `mode: fps`. `monitor fps` printed that HDR and the refresh mode were already right, changed nothing, and exited with 0.
- **`fps` from another state.** The probe then turned HDR on and selected mode 96, a fixed 240 Hz. `monitor status` reported HDR on, fixed 240 Hz and mode `none`. `monitor fps` turned HDR off, selected mode 95, and exited with 0. A read in a new process agreed, and the monitor's frequency reading, VCP `AE`, was 317.93 Hz.
- **`work` on FHD 320Hz.** `monitor work` changed nothing, said to choose UHD 160Hz with button 2, and exited with 1.
- **The main display.** On this first switch to FHD 320Hz, macOS made the laptop's screen the main display and the AOC an extended display. AeroSpace assigns workspace 1 to the main monitor, in the `[workspace-to-monitor-force-assignment]` table of [`modules/aerospace/aerospace.toml`](../../modules/aerospace/aerospace.toml), so the windows moved to the laptop's screen. While the monitor was on FHD 320Hz, I set "Use as" to "Main display" for the AOC in System Settings > Displays. After that, the window server's saved display arrangements included one with the AOC at 1920 × 1080 and 320 Hz at origin (0, 0), which is the main display's position.
- **DDC/CI.** The probe ran the same full read scans as in the night, of the standard codes and of the AOC pages `F8 E1` and `E2 A0`, and compared them with the night's scans on UHD 160Hz. The standard codes differ only in `AE`, which read 161.14 Hz on UHD 160Hz and 317.93 Hz on FHD 320Hz, and in `C0`, the usage time. The AOC pages read the same, item for item. VCP `B4` read 1 of 2 on both options. No item that these scans read reflects Dual Resolution, so the Mac has no known way to read the option. [The search for a command](#the-search-for-a-dual-resolution-command) found no way to switch it either.

After the switch back to UHD 160Hz:

- macOS selected mode 152 again by itself: looks like 1920 × 1080, 3840 × 2160 pixels, fixed 160 Hz, with HDR off. That's the resolution and scaling from before the switch to FHD 320Hz. `monitor work` had nothing to change.
- The AOC was the main display again, all windows were on it, and Brightness read 100.

Not measured:

- How long the display took to come back after each press of button 2.
- `fps` after a second switch to FHD 320Hz, and whether macOS then applies the saved arrangement that makes the AOC the main display.

## The search for a Dual Resolution command

After the probes, I looked for a way to switch Dual Resolution from the Mac, so that `fps` wouldn't need the monitor's button. I found none.

**AOC's own program has no such command.** G-Menu 3.34.0, AOC's Windows program, lists the U27G4XM as supported. Its installer came from AOC's site and was unpacked and decompiled, never run. The program sends only the items in its fixed tables for the pages `F8 E1` and `E2 A0`, and none of them is Dual Resolution. Its own "Resolution" control asks Windows to change the display mode and doesn't send anything over DDC/CI.

**No item that answers on UHD 160Hz switches it.** With MonitorControl closed, I wrote one other value to each item that answers a read and that no table identifies as an unrelated setting. I then read the item and the display for up to 6 seconds, and wrote the old value back. Two writes to known settings came first, to show that both write formats work on this monitor: speaker volume (VCP `62`) from 50 to 49 and back, and Game Color (`F8 E1 57`) from 10 to 11 and back. Both took effect and both were restored.

| Item | Read before | Written | Result |
|---|---|---|---|
| VCP `B4` | 1 of 2 | 0, then 2 | Still read 1. The item is read-only. |
| VCP `68` | 0 of 5 | 1 | Read 1. Display unchanged. Restored to 0. |
| VCP `E9`, `DA` | 0 of 2 | 2 for `E9`, 1 for `DA` | Still read 0. |
| VCP `A8` | 0 of 3 | 1 | Still read 0. |
| `E2 A0 47` | 0 of 1 | 1 | Read 1. Display unchanged. Restored to 0. |
| `F8 E1 20` | 0 of 11 | 1 | Still read 0. |
| `F8 E1 21` to `F8 E1 2F` | 0 of 1 each | 1 each | Still read 0, all fifteen. |
| `F8 E1 56` | 0 of 1 | 1 | Read 1. Display unchanged. Restored to 0. AOC's table names this item USB charging. |

After every write the AOC was still display ID 2 and online, on mode 152 with 425 modes in its list and HDR off. At the end, Brightness read 100, speaker volume 50 and VCP `B4` 1 of 2, and a camera view of the monitor showed the normal desktop. MonitorControl was opened again.

Two items weren't written because they aren't settings: `F8 E1 A3` and `E2 A0 F8` return the values of whichever item was read before them.

VCP `B4` read 1 of 2 on UHD 160Hz, and again on FHD 320Hz in [the morning's scans](#dual-resolution-on-fhd-320hz), so it doesn't report the option.

This doesn't prove that the monitor has no such command. The morning's scans on FHD 320Hz found no item that answers only there. An item that answers only on UHD 120Hz, or a command outside these codes and pages, isn't ruled out. It does mean that the `monitor` program has no command to send, so it doesn't use DDC/CI at all.

## The Nix build on macOS 27.3

Later the same day, Nix built the `monitor` program from `packages/monitor/default.nix` on this Mac. It was one build of the package alone, on the nixpkgs revision that `flake.lock` pins (`7687e73`), before anything installed it.

- The compiler was Swift 6.4.2, downloaded from the binary cache.
- The link step ran on this Mac with `ld64` 957.1 and finished. It didn't stop with `Trace/BPT trap: 5`, the crash that a comment in `hosts/m5-mbp/configuration.nix` records for every local link step on this machine.
- The built binary ran `monitor status`.
- `otool -L` lists the Swift runtime libraries under `/usr/lib/swift`, which macOS provides, and the built output refers to no other store path. The compiler stays a build input.
- Without the option `-target "arm64-apple-macosx$MACOSX_DEPLOYMENT_TARGET"`, `swiftc` ignored the deployment target that the Nix build sets, and the binary recorded the macOS version of the Mac that built it as its minimum. The derivation passes that option.
- For a build of the whole system that included the package, `nix store diff-closures` against the live system printed one line: `monitor: 0.1.0, 0.1.0-fish added, 174.0 KiB`.

## Mode list on UHD 160Hz

The list is the same with HDR off and with HDR on. These are the facts the choice of a mode depends on:

- CoreGraphics lists 369 mode numbers and MonitorPanel lists 425. Of the 425, 274 are usable for the desktop and visible to the user, 95 appear in both lists but aren't usable or visible, and 56 appear only in MonitorPanel and aren't visible.
- Every rate is a whole number from 30 to 160 Hz.
- 67 modes are Variable (`isVRR` 1). Each Variable mode has `minRefreshRate` 48, and each fixed mode has `minRefreshRate` equal to its rate.
- The `ioFlags` don't mark Variable modes. Mode 149, which is Variable, has `0x2000003`, the same as the fixed modes 154 to 165 in its geometry. Across the usable modes, Variable and fixed modes share the values `0x3` and `0x2000003`. Mode 152, the default mode, has `0x2000007`.
- A geometry is one pair of logical size and pixel size. The list has 36 usable geometries:
  - 31 have exactly one fixed 160 Hz mode and exactly one Variable 160 Hz mode.
  - 5 have no 160 Hz mode: 800 × 600 at 1x, 832 × 624 at 1x, 960 × 1080 at 1920 × 2160 pixels, 1280 × 1024 at 1x, and 1920 × 2160 at 1x.
  - 6 have a second Variable mode with a lower maximum rate: 960 × 540 at 1920 × 1080 pixels (18 and 20), 1024 × 768 at 1x (45 and 49), 1280 × 720 at 1x (64 and 76), 1280 × 720 at 2560 × 1440 pixels (63 and 69), 1920 × 1080 at 1x (151 and 156), and 2560 × 1440 at 1x (203 and 207). In this list, requiring `isVRR` 1 and 160 Hz within 0.1 Hz leaves one mode in each.

The full list follows. Each line gives the logical size, the pixel size, and then `number:rate` for every mode with that geometry. The rate is in Hz. For a Variable mode it's the maximum rate, and the minimum is 48 Hz. The letters after the rate mean:

- No letter: fixed, listed by CoreGraphics and MonitorPanel, usable for the desktop and visible.
- `V`: Variable, listed by CoreGraphics and MonitorPanel, usable for the desktop and visible.
- `x` or `Vx`: fixed or Variable, listed by both, but CoreGraphics marks it not usable for the desktop and MonitorPanel marks it not visible.
- `m` or `Vm`: fixed or Variable, listed only by MonitorPanel and not visible. CoreGraphics has no mode with that number, so the public route can't select it and it can't be a desktop candidate.

```text
400x300    800x600    330:120x 331:120Vx 332:100x 333:75x 334:72x 335:60x 336:56x
416x312    832x624    337:75Vx 338:75x
512x384    1024x768   339:160x 340:160Vx 341:144x 342:120x 343:120Vx 344:120x 345:100x 346:100x 347:75x 348:75x 349:70x 350:60x 351:60x 352:30x
640x360    1280x720   353:160x 354:160Vx 355:144x 356:120x 357:100x 358:75x 359:60x 360:60Vx 361:60x 362:50x 363:30x
640x480    640x480    372:120x 373:120Vx 374:100x 375:75x 376:72x 377:67x 378:60x
640x480    1280x960   364:160Vx 365:160x 366:144x 367:120x 368:100x 369:75x 370:60x 371:30x
640x512    1280x1024  379:75x 380:75Vx 381:60x
672x378    1344x756   382:160x 383:160Vx 384:144x 385:120x 386:100x 387:75x 388:60x 389:30x
672x504    1344x1008  390:160Vx 391:160x 392:144x 393:120x 394:100x 395:75x 396:60x 397:30x
720x400    720x400    398:70x 399:70Vx
720x480    720x480    400:60x 401:60Vx
720x576    720x576    402:50Vx 403:50x
800x450    1600x900   404:160x 405:160Vx 406:144x 407:120x 408:100x 409:75x 410:60x 411:30x
800x600    800x600    4:120 5:120V 7:100 9:75 10:72 12:60 13:56
800x600    1600x1200  0:160V 1:160 2:144 3:120 6:100 8:75 11:60 14:30
832x624    832x624    15:75V 16:75
960x540    1920x1080  17:160 18:160V 19:144 20:120V 21:120 22:100 23:75 24:60 25:50 26:30 412:120x 413:60x
960x1080   1920x2160  27:60 28:60V
1024x576   1024x576   31:160 32:160V 34:144 36:120 38:100 40:75 42:60 44:30
1024x576   2048x1152  29:160 30:160V 33:144 35:120 37:100 39:75 41:60 43:30
1024x768   1024x768   45:160V 46:160 47:144 48:120 49:120V 50:100 51:75 52:70 53:60 54:30 414:120x 415:100x 416:75x 417:60x
1024x768   2048x1536  274:160Vm 275:160m 276:144m 277:120m 278:100m 279:75m 280:60m 281:30m
1152x648   2304x1296  55:160 56:160V 57:144 58:120 59:100 60:75 61:60 62:30
1280x720   1280x720   64:160V 65:160 67:144 71:120 72:100 75:75 76:60V 78:60 79:50 81:30 420:60x
1280x720   2560x1440  63:160V 66:160 68:144 69:144V 70:120 73:100 74:75 77:60 80:30 418:144x 419:120x
1280x960   1280x960   82:160V 83:160 84:144 85:120 86:100 87:75 88:60 89:30
1280x960   2560x1920  282:160m 283:160Vm 284:144m 285:120m 286:100m 287:75m 288:60m 289:30m
1280x1024  1280x1024  90:75 91:75V 92:60
1344x756   1344x756   93:160 94:160V 95:144 96:120 97:100 98:75 99:60 100:30
1344x756   2688x1512  290:160Vm 291:160m 292:144m 293:120m 294:100m 295:75m 296:60m 297:30m
1344x1008  1344x1008  101:160V 102:160 103:144 104:120 105:100 106:75 107:60 108:30
1344x1008  2688x2016  298:160m 299:160Vm 300:144m 301:120m 302:100m 303:75m 304:60m 305:30m
1504x846   3008x1692  109:160 110:160V 111:144 112:120 113:100 114:75 115:60 116:30
1600x900   1600x900   117:160V 118:160 121:144 123:120 125:100 127:75 130:60 132:30
1600x900   3200x1800  119:160 120:160V 122:144 124:120 126:100 128:75 129:60 131:30
1600x1200  1600x1200  133:160 134:160V 135:144 136:120 137:100 138:75 139:60 140:30
1600x1200  3200x2400  306:160m 307:160Vm 308:144m 309:120m 310:100m 311:75m 312:60m 313:30m
1680x945   3360x1890  141:160V 142:160 143:144 144:120 145:100 146:75 147:60 148:30
1920x1080  1920x1080  150:160 151:160V 153:144 156:120V 157:120 159:100 160:75 163:60 164:50 166:30 421:120x 422:60x
1920x1080  3840x2160  149:160V 152:160 154:144 155:120 158:100 161:75 162:60 165:30
1920x2160  1920x2160  167:60 168:60V
2048x1152  2048x1152  169:160 171:160V 174:144 175:120 178:100 180:75 181:60 183:30
2048x1152  4096x2304  170:160 172:160V 173:144 176:120 177:100 179:75 182:60 184:30
2304x1296  2304x1296  187:160 188:160V 190:144 191:120 193:100 196:75 198:60 200:30
2304x1296  4608x2592  185:160V 186:160 189:144 192:120 194:100 195:75 197:60 199:30
2560x1440  2560x1440  203:160V 204:160 205:144 207:144V 208:120 211:100 212:75 214:60 217:30 423:144x 424:120x
2560x1440  5120x2880  201:160V 202:160 206:144 209:120 210:100 213:75 215:60 216:30
3008x1692  3008x1692  220:160 221:160V 222:144 224:120 226:100 229:75 230:60 232:30
3008x1692  6016x3384  218:160 219:160V 223:144 225:120 227:100 228:75 231:60 233:30
3200x1800  3200x1800  236:160 237:160V 239:144 241:120 243:100 245:75 247:60 249:30
3200x1800  6400x3600  234:160V 235:160 238:144 240:120 242:100 244:75 246:60 248:30
3360x1890  3360x1890  251:160 253:160V 255:144 256:120 258:100 261:75 263:60 264:30
3360x1890  6720x3780  250:160 252:160V 254:144 257:120 259:100 260:75 262:60 265:30
3840x2160  3840x2160  266:160 267:160V 268:144 269:120 270:100 271:75 272:60 273:30
3840x2160  7680x4320  314:160Vm 315:160m 316:144m 317:144Vm 318:120m 319:120Vm 320:100m 321:75Vm 322:75m 323:72m 324:70m 325:60m 326:60Vm 327:56m 328:50m 329:30m
```

## Mode list on FHD 320Hz

The probe read this list once in the morning, with HDR off, on the mode that macOS had selected. These are the facts the choice of a mode depends on:

- CoreGraphics lists 183 mode numbers and MonitorPanel lists 247. Of the 247, 94 are usable for the desktop and visible to the user, 89 appear in both lists but aren't usable or visible, and 64 appear only in MonitorPanel. MonitorPanel marks 8 of those 64 visible: modes 88 to 93 at 1600 × 1200 at 1x, and modes 100 and 101 at 2560 × 1440 at 1x.
- Every rate is one of the whole numbers 50, 56, 60, 67, 70, 72, 75, 100, 120, 240 and 320 Hz.
- 49 modes are Variable, 36 of them listed by CoreGraphics. Each Variable mode has `minRefreshRate` 48, and each fixed mode has `minRefreshRate` equal to its rate.
- The `ioFlags` don't mark Variable modes on this option either. Mode 94, which is Variable, has `0x2000003`, the same as the fixed modes 96 to 99 in its geometry. Mode 95, the default mode, has `0x2000007`.
- The list has 16 usable geometries:
  - 13 have exactly one fixed 320 Hz mode and exactly one Variable 320 Hz mode.
  - 3 have no usable 320 Hz mode: 832 × 624 at 1x, 1280 × 720 at 2560 × 1440 pixels, whose 320 Hz modes 108 and 109 appear only in MonitorPanel, and 1280 × 1024 at 1x.
  - 3 have a second Variable mode with a lower maximum rate: 800 × 600 at 1x (1 and 8), 1024 × 768 at 1x (43 and 46), and 1280 × 720 at 1x (53 and 58).
- 1920 × 1080 at 1x has one fixed 320 Hz mode, 95, which `fps` selects. The geometry I use on UHD 160Hz, 1920 × 1080 at 3840 × 2160 pixels, appears only in MonitorPanel on this option, so the public route can't select it.

The full list follows, in the same form and with the same letters as [the list on UHD 160Hz](#mode-list-on-uhd-160hz). An `m` mode on UHD 160Hz is never visible, but here MonitorPanel marks the `m` modes 88 to 93, 100 and 101 visible.

```text
400x300    800x600    158:320Vx 159:320x 160:240x 161:120x 162:120Vx 163:120x 164:100x 165:75x 166:72x 167:60x 168:60x 169:56x 170:50x
416x312    832x624    171:75x 172:75Vx
512x384    1024x768   173:320Vx 174:320x 175:240x 176:120x 177:120Vx 178:120x 179:100x 180:75x 181:70x 182:60x 183:60x 184:50x
640x360    1280x720   185:320x 186:320Vx 187:240x 188:120x 189:60Vx 190:60x 191:60x 192:50x 193:50x
640x480    640x480    200:320x 201:320Vx 202:240x 203:120x 204:120Vx 205:120x 206:100x 207:75x 208:72x 209:67x 210:60x 211:60x 212:50x
640x480    1280x960   194:320Vx 195:320x 196:240x 197:120x 198:60x 199:50x
640x512    1280x1024  213:75Vx 214:75x 215:60x
672x378    1344x756   216:320Vx 217:320x 218:240x 219:120x 220:60x 221:50x
672x504    1344x1008  222:320x 223:320Vx 224:240x 225:120x 226:60x 227:50x
720x400    720x400    228:70x 229:70Vx
720x480    720x480    230:60Vx 231:60x
720x576    720x576    232:50x 233:50Vx
800x450    1600x900   234:320x 235:320Vx 236:240x 237:120x 238:60x 239:50x
800x600    800x600    1:320V 2:320 5:240 7:120 8:120V 9:100 10:75 11:72 13:60 14:56 16:50 240:120x 241:60x
800x600    1600x1200  0:320V 3:320 4:240 6:120 12:60 15:50
832x624    832x624    17:75 18:75V
960x540    960x540    19:320 22:320V 24:240 26:120 28:60 30:50
960x540    1920x1080  20:320V 21:320 23:240 25:120 27:60 29:50
1024x576   1024x576   33:320 34:320V 36:240 38:120 40:60 42:50
1024x576   2048x1152  31:320 32:320V 35:240 37:120 39:60 41:50
1024x768   1024x768   43:320V 44:320 45:240 46:120V 47:120 48:100 49:75 50:70 51:60 52:50 242:120x 243:60x
1024x768   2048x1536  102:320m 103:320Vm 104:240m 105:120m 106:60m 107:50m
1280x720   1280x720   53:320V 54:320 55:240 56:120 58:60V 59:60 60:50 245:60x 246:50x
1280x720   2560x1440  57:120V 108:320m 109:320Vm 110:240m 111:120m 112:60m 113:50m 244:120x
1280x960   1280x960   61:320V 62:320 63:240 64:120 65:60 66:50
1280x960   2560x1920  114:320m 115:320Vm 116:240m 117:120m 118:60m 119:50m
1280x1024  1280x1024  67:75 68:75V 69:60
1344x756   1344x756   70:320 71:320V 72:240 73:120 74:60 75:50
1344x756   2688x1512  120:320m 121:320Vm 122:240m 123:120m 124:60m 125:50m
1344x1008  1344x1008  76:320V 77:320 78:240 79:120 80:60 81:50
1344x1008  2688x2016  126:320m 127:320Vm 128:240m 129:120m 130:60m 131:50m
1600x900   1600x900   82:320V 83:320 84:240 85:120 86:60 87:50
1600x900   3200x1800  132:320Vm 133:320m 134:240m 135:120m 136:60m 137:50m
1600x1200  1600x1200  88:320Vm 89:320m 90:240m 91:120m 92:60m 93:50m
1600x1200  3200x2400  138:320m 139:320Vm 140:240m 141:120m 142:60m 143:50m
1920x1080  1920x1080  94:320V 95:320 96:240 97:120 98:60 99:50
1920x1080  3840x2160  144:320Vm 145:320m 146:240m 147:120Vm 148:120m 149:100m 150:75m 151:75Vm 152:72m 153:70m 154:60m 155:60Vm 156:56m 157:50m
2560x1440  2560x1440  100:120m 101:120Vm
```
