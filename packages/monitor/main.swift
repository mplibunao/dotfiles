// Entry point of the `monitor` command for host m5-mbp, and every call into
// macOS. modes.swift holds the presets and the choice of a mode, which don't
// need a display. docs/investigations/2026-12-21-monitor-modes.md records the probes
// behind the routes used here: SkyLight for HDR, and a CoreGraphics
// configuration transaction for the refresh mode.
//
// Output names the display by its model only. It never prints a serial
// number, a display UUID or a registry dump, because it gets pasted into a
// public repository.
import AppKit
import CoreGraphics
import Foundation

let modelName = "U27G4XM"
// The slowest change in the probes read back 1.5 s after the call began, and
// the first read after the call returned already showed the new value.
let readBackLimitNanoseconds: UInt64 = 3_000_000_000
let pollInterval: TimeInterval = 0.1

let usage = """
Usage: monitor work|play|watch|fps|status|--help

Switches the AOC U27G4XM between display modes by changing HDR and the
refresh mode. work, play and watch keep the current resolution and scaling.

  work    HDR off, fixed 160 Hz. For coding.
  play    HDR on, Variable refresh up to 160 Hz. For games.
  watch   HDR on, fixed 160 Hz. For movies.
  fps     HDR off, fixed 320 Hz at 1920 x 1080. For fast shooter games.
          First choose FHD 320Hz with button 2 on the monitor.
  status  Print the current state without changing anything.
  --help  Print this help.

work, play and watch need the monitor's UHD 160Hz option. When the monitor
is on the other option, a mode changes nothing and says which to choose.

Exit status: 0 on success, 1 when the monitor is missing or a step fails,
2 for invalid usage.
"""

// MARK: Output

func printError(_ line: String) {
  FileHandle.standardError.write(Data("monitor: \(line)\n".utf8))
}

func usageError(_ reason: String) -> Never {
  printError(reason)
  FileHandle.standardError.write(Data((usage + "\n").utf8))
  exit(2)
}

func hertz(_ rate: Double) -> String {
  rate == rate.rounded() ? String(Int(rate)) : String(format: "%.2f", rate)
}

func describe(_ geometry: Geometry) -> String {
  "looks like \(geometry.logicalWidth) x \(geometry.logicalHeight), "
    + "\(geometry.pixelWidth) x \(geometry.pixelHeight) pixels"
}

func describe(_ request: RefreshRequest) -> String {
  request.variable ? "variable up to \(hertz(request.rate)) Hz" : "fixed \(hertz(request.rate)) Hz"
}

func describe(_ mode: DisplayMode, minimumRate: Double?) -> String {
  guard mode.isVariable else { return "fixed \(hertz(mode.refreshRate)) Hz" }
  guard let minimumRate else { return "variable up to \(hertz(mode.refreshRate)) Hz" }
  return "variable, \(hertz(minimumRate)) to \(hertz(mode.refreshRate)) Hz"
}

extension Geometry {
  init(_ mode: CGDisplayMode) {
    self.init(
      logicalWidth: mode.width, logicalHeight: mode.height,
      pixelWidth: mode.pixelWidth, pixelHeight: mode.pixelHeight)
  }
}

// MARK: SkyLight (private): HDR

typealias DisplayPredicate = @convention(c) (UInt32) -> Bool
typealias SetHDRMode = @convention(c) (UInt32, Int32) -> Int32

struct SkyLight {
  let supportsHDR: DisplayPredicate
  let isHDREnabled: DisplayPredicate
  let setHDREnabled: SetHDRMode
}

func skyLightSymbol(_ name: String) -> UnsafeMutableRawPointer? {
  dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW)
    .flatMap { dlsym($0, name) }
}

/// status needs only the getter, so it reads HDR even if the other two are gone.
func loadHDRGetter() -> DisplayPredicate? {
  skyLightSymbol("SLSDisplayIsHDRModeEnabled").map { unsafeBitCast($0, to: DisplayPredicate.self) }
}

func loadSkyLight() -> SkyLight? {
  guard let supports = skyLightSymbol("SLSDisplaySupportsHDRMode"),
    let isEnabled = loadHDRGetter(),
    let setEnabled = skyLightSymbol("SLSDisplaySetHDRModeEnabled")
  else { return nil }
  return SkyLight(
    supportsHDR: unsafeBitCast(supports, to: DisplayPredicate.self),
    isHDREnabled: isEnabled,
    setHDREnabled: unsafeBitCast(setEnabled, to: SetHDRMode.self))
}

// MARK: MonitorPanel (private): which modes are Variable

// MonitorPanel's getters return plain C values, which perform(_:) can't
// return, so each call goes through the method's implementation cast to a C
// function type.
typealias BoolGetter = @convention(c) (NSObject, Selector) -> Bool
typealias Int32Getter = @convention(c) (NSObject, Selector) -> Int32
typealias FloatGetter = @convention(c) (NSObject, Selector) -> Float

func implementation<F>(_ object: NSObject, _ name: String, as type: F.Type) -> F? {
  let selector = NSSelectorFromString(name)
  guard object.responds(to: selector) else { return nil }
  return unsafeBitCast(object.method(for: selector), to: type)
}

func bool(of object: NSObject, _ name: String) -> Bool? {
  implementation(object, name, as: BoolGetter.self).map { $0(object, NSSelectorFromString(name)) }
}

func int32(of object: NSObject, _ name: String) -> Int32? {
  implementation(object, name, as: Int32Getter.self).map { $0(object, NSSelectorFromString(name)) }
}

func float(of object: NSObject, _ name: String) -> Float? {
  implementation(object, name, as: FloatGetter.self).map { $0(object, NSSelectorFromString(name)) }
}

func objectValue(of object: NSObject, _ name: String) -> AnyObject? {
  let selector = NSSelectorFromString(name)
  guard object.responds(to: selector) else { return nil }
  return object.perform(selector)?.takeUnretainedValue()
}

let monitorPanelSelectors: [(className: String, selectors: [String])] = [
  ("MPDisplayMgr", ["displays"]),
  ("MPDisplay", ["displayID", "allModes"]),
  ("MPDisplayMode", ["modeNumber", "width", "height", "pixelsWide", "pixelsHigh", "isVRR"]),
]

/// Loads MonitorPanel and returns why it can't be used, or nil when every
/// class and selector the command needs is there. minRefreshRate isn't
/// required: it's only printed, and only when MonitorPanel has it.
func loadMonitorPanel() -> String? {
  guard
    dlopen("/System/Library/PrivateFrameworks/MonitorPanel.framework/MonitorPanel", RTLD_NOW)
      != nil
  else { return "MonitorPanel did not load." }
  var missing: [String] = []
  for (className, selectors) in monitorPanelSelectors {
    guard let cls = NSClassFromString(className) else {
      missing.append(className)
      continue
    }
    for name in selectors where !cls.instancesRespond(to: NSSelectorFromString(name)) {
      missing.append("\(className).\(name)")
    }
  }
  return missing.isEmpty ? nil : "MonitorPanel lacks \(missing.joined(separator: ", "))."
}

func geometry(of entry: NSObject) -> Geometry? {
  guard let width = int32(of: entry, "width"), let height = int32(of: entry, "height"),
    let pixelWidth = int32(of: entry, "pixelsWide"), let pixelHeight = int32(of: entry, "pixelsHigh")
  else { return nil }
  return Geometry(
    logicalWidth: Int(width), logicalHeight: Int(height),
    pixelWidth: Int(pixelWidth), pixelHeight: Int(pixelHeight))
}

// MARK: Display lookup

enum LookupFailure: Error {
  case noDisplays, notFound, asleep
  case several(Int)

  var message: String {
    switch self {
    case .noDisplays:
      return "no display is visible to this process. Run monitor in the logged-in desktop session."
    case .notFound:
      return "found no \(modelName) that is connected, awake and not mirrored. "
        + "Reconnect or wake the monitor, then run monitor again."
    case .asleep:
      return "the \(modelName) is asleep. Wake it, then run monitor again."
    case .several(let count):
      return "\(count) displays are named \(modelName), so the target is ambiguous."
    }
  }
}

func onlineDisplayIDs() -> [CGDirectDisplayID] {
  var count: UInt32 = 0
  guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
  var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
  guard CGGetOnlineDisplayList(count, &ids, &count) == .success else { return [] }
  return Array(ids.prefix(Int(count)))
}

func screenNames() -> [CGDirectDisplayID: String] {
  var names: [CGDirectDisplayID: String] = [:]
  for screen in NSScreen.screens {
    if let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
    {
      names[number.uint32Value] = screen.localizedName
    }
  }
  return names
}

/// Finds the one online display that isn't built in, isn't mirrored and is
/// named U27G4XM. The lookup ignores every other display, so a second monitor
/// never makes the target ambiguous. A second U27G4XM does.
func findDisplay() -> Result<CGDirectDisplayID, LookupFailure> {
  let ids = onlineDisplayIDs()
  let names = screenNames()
  if ids.isEmpty || names.isEmpty { return .failure(.noDisplays) }
  let matches = ids.filter {
    CGDisplayIsBuiltin($0) == 0 && CGDisplayIsInMirrorSet($0) == 0 && names[$0] == modelName
  }
  guard matches.count == 1 else {
    return .failure(matches.isEmpty ? .notFound : .several(matches.count))
  }
  if CGDisplayIsAsleep(matches[0]) != 0 { return .failure(.asleep) }
  return .success(matches[0])
}

// MARK: Modes

struct ReadFailure: Error {
  let message: String
  init(_ message: String) { self.message = message }
}

struct ModeReading {
  let current: DisplayMode
  let currentMinimumRate: Double?
  let modes: [DisplayMode]
  let coreGraphicsModes: [Int32: CGDisplayMode]
}

/// Reads the mode list and joins CoreGraphics to MonitorPanel by mode number.
/// Variable comes from MonitorPanel's isVRR, because CoreGraphics' ioFlags
/// don't mark Variable modes on this monitor and a Variable mode reports its
/// highest rate. A mode the two frameworks don't agree on stops the read
/// rather than being guessed. `currentMode` is the CoreGraphics sample the
/// caller took, and the joined current mode must agree with it.
func readModes(_ id: CGDirectDisplayID, current currentMode: CGDisplayMode)
  -> Result<ModeReading, ReadFailure>
{
  guard let managerClass = NSClassFromString("MPDisplayMgr") as? NSObject.Type else {
    return .failure(ReadFailure("MonitorPanel has no MPDisplayMgr."))
  }
  let manager = managerClass.init()
  return withExtendedLifetime(manager) { () -> Result<ModeReading, ReadFailure> in
    let displays = (objectValue(of: manager, "displays") as? [NSObject]) ?? []
    let matching = displays.filter {
      int32(of: $0, "displayID").map { UInt32(bitPattern: $0) } == id
    }
    guard matching.count == 1 else {
      return .failure(ReadFailure("MonitorPanel lists \(matching.count) displays with this display ID."))
    }
    var entries: [Int32: [NSObject]] = [:]
    for entry in (objectValue(of: matching[0], "allModes") as? [NSObject]) ?? [] {
      if let number = int32(of: entry, "modeNumber") { entries[number, default: []].append(entry) }
    }

    // Without this option CoreGraphics leaves out every HiDPI mode, including
    // mode 152, the monitor's default mode on UHD 160Hz.
    let options = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
    let listed = (CGDisplayCopyAllDisplayModes(id, options) as? [CGDisplayMode]) ?? []
    let timesListed = Dictionary(grouping: listed, by: \.ioDisplayModeID).mapValues(\.count)

    var modes: [DisplayMode] = []
    var coreGraphicsModes: [Int32: CGDisplayMode] = [:]
    for mode in listed {
      let number = mode.ioDisplayModeID
      guard timesListed[number] == 1, let found = entries[number], found.count == 1,
        geometry(of: found[0]) == Geometry(mode), let variable = bool(of: found[0], "isVRR")
      else {
        return .failure(
          ReadFailure(
            "CoreGraphics and MonitorPanel don't agree on mode number \(number), "
              + "so monitor can't tell whether it is Variable."))
      }
      modes.append(
        DisplayMode(
          number: number, geometry: Geometry(mode), refreshRate: mode.refreshRate,
          isVariable: variable, isUsableForDesktop: mode.isUsableForDesktopGUI()))
      coreGraphicsModes[number] = mode
    }
    guard let current = modes.first(where: { $0.number == currentMode.ioDisplayModeID }) else {
      return .failure(
        ReadFailure("the current mode number \(currentMode.ioDisplayModeID) isn't in the mode list."))
    }
    guard current.geometry == Geometry(currentMode),
      abs(current.refreshRate - currentMode.refreshRate) <= RefreshRequest.tolerance
    else {
      return .failure(ReadFailure("the mode list changed while it was read."))
    }
    // The join above leaves exactly one entry for the current mode number.
    let currentEntry = entries[current.number]?.first
    let currentMinimum = currentEntry.flatMap { float(of: $0, "minRefreshRate") }
    return .success(
      ModeReading(
        current: current, currentMinimumRate: currentMinimum.map(Double.init), modes: modes,
        coreGraphicsModes: coreGraphicsModes))
  }
}

enum ConfigureFailure: Error {
  /// The transaction was never completed, so the display wasn't changed.
  case beforeCommit(String)
  /// Completing the transaction failed, so the display's mode is unknown.
  case atCommit(String)
}

/// Selects `mode` in a configuration transaction. With the permanent option
/// the mode stays after the command exits. With the app-only option it would
/// revert.
func configure(_ id: CGDirectDisplayID, to mode: CGDisplayMode) -> ConfigureFailure? {
  var config: CGDisplayConfigRef?
  let begin = CGBeginDisplayConfiguration(&config)
  guard begin == .success, let config else {
    return .beforeCommit("CGBeginDisplayConfiguration returned \(begin.rawValue).")
  }
  let set = CGConfigureDisplayWithDisplayMode(config, id, mode, nil)
  guard set == .success else {
    CGCancelDisplayConfiguration(config)
    return .beforeCommit("CGConfigureDisplayWithDisplayMode returned \(set.rawValue).")
  }
  let complete = CGCompleteDisplayConfiguration(config, .permanently)
  guard complete == .success else {
    return .atCommit("CGCompleteDisplayConfiguration returned \(complete.rawValue).")
  }
  return nil
}

/// Polls on the monotonic clock until `matches` accepts the display or the
/// read-back limit passes. Each poll looks the display up again and passes
/// `matches` the ID it found, because macOS may give the display a new ID while
/// it renegotiates the signal. A failed lookup skips `matches`.
/// `lastLookupFailure` is the failure of the final poll, or nil when that poll
/// found the display. A poll that starts before the limit runs to completion,
/// so the last check can land after the limit.
func waitForDisplayReadBack(_ matches: (CGDirectDisplayID) -> Bool)
  -> (matched: Bool, lastLookupFailure: LookupFailure?)
{
  let deadline = DispatchTime.now().uptimeNanoseconds + readBackLimitNanoseconds
  var lastLookupFailure: LookupFailure?
  while true {
    switch findDisplay() {
    case .failure(let failure):
      lastLookupFailure = failure
    case .success(let current):
      lastLookupFailure = nil
      if matches(current) { return (true, nil) }
    }
    if DispatchTime.now().uptimeNanoseconds >= deadline { return (false, lastLookupFailure) }
    Thread.sleep(forTimeInterval: pollInterval)
  }
}

// MARK: Status

struct Reading {
  var resolution: Geometry?
  var hdr: Bool?
  var modes: ModeReading?
  var problems: [String] = []
}

/// Reads every field once. The resolution and the refresh mode come from one
/// CoreGraphics sample, so the fields never describe two different modes.
func readState(
  _ id: CGDirectDisplayID, isHDREnabled: DisplayPredicate?, monitorPanelProblem: String?
) -> Reading {
  var reading = Reading()
  if let isHDREnabled {
    reading.hdr = isHDREnabled(id)
  } else {
    reading.problems.append("HDR: SkyLight lacks SLSDisplayIsHDRModeEnabled.")
  }
  guard let currentMode = CGDisplayCopyDisplayMode(id) else {
    reading.problems.append("resolution and refresh: CoreGraphics reports no current mode.")
    return reading
  }
  reading.resolution = Geometry(currentMode)
  if let monitorPanelProblem {
    reading.problems.append("refresh: \(monitorPanelProblem)")
  } else {
    switch readModes(id, current: currentMode) {
    case .success(let modes): reading.modes = modes
    case .failure(let failure): reading.problems.append("refresh: \(failure.message)")
    }
  }
  return reading
}

/// Prints the fields of a reading. A field that couldn't be read prints as
/// unavailable, and the mode is named only when HDR and the refresh mode were
/// both read.
func printFields(_ reading: Reading) {
  let mode: String
  if let hdr = reading.hdr, let modes = reading.modes {
    mode = Preset.matching(hdr: hdr, mode: modes.current)?.rawValue ?? "none"
  } else {
    mode = "unavailable"
  }
  let refresh = reading.modes.map {
    "\(describe($0.current, minimumRate: $0.currentMinimumRate)), mode number \($0.current.number)"
  }
  print("display:    \(modelName)")
  print("resolution: \(reading.resolution.map(describe) ?? "unavailable")")
  print("HDR:        \(reading.hdr.map { $0 ? "on" : "off" } ?? "unavailable")")
  print("refresh:    \(refresh ?? "unavailable")")
  print("mode:       \(mode)")
}

func runStatus() -> Never {
  let isHDREnabled = loadHDRGetter()
  let monitorPanelProblem = loadMonitorPanel()
  let id: CGDirectDisplayID
  switch findDisplay() {
  case .success(let found): id = found
  case .failure(let failure):
    printError("find the display: \(failure.message)")
    exit(1)
  }
  let reading = readState(id, isHDREnabled: isHDREnabled, monitorPanelProblem: monitorPanelProblem)
  printFields(reading)
  for problem in reading.problems { printError("status: \(problem)") }
  exit(reading.problems.isEmpty ? 0 : 1)
}

// MARK: Mode runs

final class ModeRun {
  let preset: Preset
  var confirmed: [String] = []
  var changeSent = false

  init(preset: Preset) { self.preset = preset }

  /// Stops at the first failed stage. Nothing is retried or rolled back: the
  /// error names what is confirmed and what is unknown, and the person decides.
  func stop(_ stage: String, _ reason: String, unknown: String? = nil) -> Never {
    printError("\(stage): \(reason)")
    if changeSent {
      printError("confirmed: \(confirmed.isEmpty ? "nothing" : confirmed.joined(separator: ", ")).")
      if let unknown { printError("unknown: \(unknown). The change was sent but not confirmed.") }
      printError(
        "run 'monitor status', then 'monitor \(preset.rawValue)' again, "
          + "or use System Settings > Displays.")
    } else {
      printError("nothing was changed.")
    }
    exit(1)
  }

  /// The last failed lookup of a read-back, which carries the instruction to
  /// reconnect or wake the monitor.
  func lookupNote(_ failure: LookupFailure?) -> String {
    failure.map { " The last read failed: \($0.message)" } ?? ""
  }

  func lookUp(_ stage: String, unknown: String? = nil) -> CGDirectDisplayID {
    switch findDisplay() {
    case .success(let id): return id
    case .failure(let failure): stop(stage, failure.message, unknown: unknown)
    }
  }

  func modes(_ id: CGDirectDisplayID, _ stage: String) -> ModeReading {
    guard let currentMode = CGDisplayCopyDisplayMode(id) else {
      stop(stage, "CoreGraphics reports no current mode.")
    }
    switch readModes(id, current: currentMode) {
    case .success(let reading): return reading
    case .failure(let failure): stop(stage, failure.message)
    }
  }

  func choose(_ reading: ModeReading, _ stage: String) -> ModeChoice {
    switch chooseMode(for: preset, current: reading.current, in: reading.modes) {
    case .success(let choice):
      return choice
    case .failure(.wrongOption(let needed)):
      let seen = needed == .fhd320 ? "macOS lists no 320 Hz mode" : "macOS lists a 320 Hz mode"
      stop(
        stage,
        "\(seen), so the monitor isn't on its \(needed.rawValue) option. Choose \(needed.rawValue) "
          + "with button 2 on the monitor, then run 'monitor \(preset.rawValue)' again.")
    case .failure(.noCandidate):
      stop(stage, noCandidateReason(reading))
    case .failure(.ambiguous(let numbers)):
      stop(
        stage,
        "mode numbers \(numbers.map(String.init).joined(separator: ", ")) all qualify for "
          + "\(describe(preset.refresh)), and nothing tells them apart.")
    }
  }

  func noCandidateReason(_ reading: ModeReading) -> String {
    let request = describe(preset.refresh)
    if let geometry = preset.geometry {
      return "macOS lists no \(request) mode at \(describe(geometry))."
    }
    let geometry = reading.current.geometry
    let sizeOffersRate = reading.modes.contains {
      $0.geometry == geometry && abs($0.refreshRate - preset.refresh.rate) <= RefreshRequest.tolerance
    }
    if sizeOffersRate {
      return "macOS lists no \(request) mode at \(describe(geometry)), "
        + "and monitor keeps the resolution and scaling."
    }
    return "macOS lists no \(hertz(preset.refresh.rate)) Hz mode at \(describe(geometry)). "
      + "work, play and watch need the monitor's \(DualResolutionOption.uhd160.rawValue) option, "
      + "chosen with button 2, and a resolution that offers \(hertz(preset.refresh.rate)) Hz "
      + "in System Settings > Displays."
  }

  func run(_ skyLight: SkyLight) -> Never {
    var id = lookUp("find the display")
    let initial = modes(id, "read the refresh modes")
    _ = choose(initial, "choose the refresh mode")
    if preset.hdr && !skyLight.supportsHDR(id) {
      stop(
        "check HDR support",
        "macOS reports that the \(modelName) can't use HDR now. "
          + "Check that HDR isn't turned off in the monitor's menu, and check the cable.")
    }

    // HDR changes first, and the refresh mode is chosen again from a list read
    // after it, because an HDR change can rebuild the mode list.
    let wantHDR = preset.hdr
    let onOff = wantHDR ? "on" : "off"
    if skyLight.isHDREnabled(id) == wantHDR {
      print("HDR is already \(onOff).")
    } else {
      print("Turning HDR \(onOff).")
      changeSent = true
      let result = skyLight.setHDREnabled(id, wantHDR ? 1 : 0)
      if result != 0 { stop("turn HDR \(onOff)", "SkyLight returned error \(result).", unknown: "HDR") }
      // macOS may give the display a new ID when it renegotiates the signal, so
      // every read after a change looks the display up again.
      let hdrReadBack = waitForDisplayReadBack { skyLight.isHDREnabled($0) == wantHDR }
      if !hdrReadBack.matched {
        stop(
          "turn HDR \(onOff)",
          "HDR didn't read \(onOff) within 3 seconds." + lookupNote(hdrReadBack.lastLookupFailure),
          unknown: "HDR")
      }
      print("HDR is \(onOff).")
    }
    confirmed.append("HDR \(onOff)")

    id = lookUp("find the display after the HDR change")
    let reading = modes(id, "read the refresh modes after the HDR change")
    if preset.geometry == nil && reading.current.geometry != initial.current.geometry {
      stop(
        "read the refresh modes after the HDR change",
        "the resolution changed from \(describe(initial.current.geometry)) to "
          + "\(describe(reading.current.geometry)) when HDR changed.")
    }
    let refresh = describe(preset.refresh)
    // A changed refresh mode counts as confirmed only after the final check's
    // join: the poll compares a bare mode number, which only tells it when to
    // stop waiting.
    var unconfirmedRefresh: String?
    switch choose(reading, "choose the refresh mode after the HDR change") {
    case .keep:
      print("The refresh mode is already \(refresh).")
      confirmed.append(refresh)
    case .change(let target):
      guard let mode = reading.coreGraphicsModes[target.number] else {
        stop("select \(refresh)", "mode number \(target.number) has no CoreGraphics mode.")
      }
      print("Selecting \(refresh), mode number \(target.number).")
      switch configure(id, to: mode) {
      case nil:
        changeSent = true
      case .beforeCommit(let error):
        stop("select \(refresh)", error)
      case .atCommit(let error):
        changeSent = true
        stop("select \(refresh)", error, unknown: "the refresh mode")
      }
      unconfirmedRefresh = "the refresh mode"
      let refreshReadBack = waitForDisplayReadBack {
        CGDisplayCopyDisplayMode($0)?.ioDisplayModeID == target.number
      }
      if !refreshReadBack.matched {
        stop(
          "select \(refresh)",
          "the display didn't report mode number \(target.number) within 3 seconds."
            + lookupNote(refreshReadBack.lastLookupFailure),
          unknown: unconfirmedRefresh)
      }
    }

    id = lookUp("final check", unknown: unconfirmedRefresh)
    let final = readState(id, isHDREnabled: skyLight.isHDREnabled, monitorPanelProblem: nil)
    // The final reading replaces the earlier read-backs, so an error report
    // lists as confirmed only what this reading shows.
    var wrong: [String] = []
    confirmed = []
    if let hdr = final.hdr {
      if hdr == wantHDR {
        confirmed.append("HDR \(onOff)")
      } else {
        wrong.append("HDR reads \(hdr ? "on" : "off").")
      }
    }
    guard final.problems.isEmpty, let modes = final.modes else {
      stop("final check", (wrong + final.problems).joined(separator: " "), unknown: unconfirmedRefresh)
    }
    if preset.refresh.matches(modes.current) {
      confirmed.append(refresh)
    } else {
      wrong.append(
        "the refresh mode reads \(describe(modes.current, minimumRate: modes.currentMinimumRate)).")
    }
    let expectedGeometry = preset.geometry ?? initial.current.geometry
    if modes.current.geometry != expectedGeometry {
      wrong.append("the resolution reads \(describe(modes.current.geometry)).")
    }
    if !wrong.isEmpty { stop("final check", wrong.joined(separator: " ")) }
    print("")
    printFields(final)
    exit(0)
  }
}

func runPreset(_ preset: Preset) -> Never {
  let run = ModeRun(preset: preset)
  guard let skyLight = loadSkyLight() else {
    run.stop(
      "check macOS support",
      "SkyLight lacks SLSDisplaySupportsHDRMode, SLSDisplayIsHDRModeEnabled "
        + "or SLSDisplaySetHDRModeEnabled.")
  }
  if let problem = loadMonitorPanel() { run.stop("check macOS support", problem) }
  run.run(skyLight)
}

// MARK: Arguments

// Line buffering keeps each stage line visible even when output goes to a
// pipe, so an interrupted run shows where it stopped.
setvbuf(stdout, nil, _IOLBF, 0)

let arguments = Array(CommandLine.arguments.dropFirst())
if arguments.count != 1 {
  usageError(
    arguments.isEmpty ? "expected one argument." : "expected one argument, got \(arguments.count).")
}
switch arguments[0] {
case "--help":
  print(usage)
case "status":
  runStatus()
default:
  guard let preset = Preset(rawValue: arguments[0]) else {
    usageError("unknown argument '\(arguments[0])'.")
  }
  runPreset(preset)
}
