// The presets and the choice of one display mode from the list macOS reports,
// on plain values. It doesn't need a display, so tests/monitor-modes-test.swift can
// run it against a copied mode list. main.swift builds the list and makes
// every call into macOS.
import Foundation

/// A logical size and a pixel size: the resolution and the scaling.
struct Geometry: Equatable {
  let logicalWidth: Int
  let logicalHeight: Int
  let pixelWidth: Int
  let pixelHeight: Int
}

/// One display mode, joined from CoreGraphics and MonitorPanel by mode number.
struct DisplayMode: Equatable {
  let number: Int32
  let geometry: Geometry
  /// For a Variable mode, the highest rate.
  let refreshRate: Double
  let isVariable: Bool
  let isUsableForDesktop: Bool
}

/// A refresh mode: fixed at `rate`, or Variable with `rate` as its highest rate.
struct RefreshRequest: Equatable {
  let variable: Bool
  let rate: Double

  /// Listed rates are whole numbers at least 1 Hz apart, so 0.1 Hz matches
  /// one rate and never its neighbor.
  static let tolerance = 0.1

  func matches(_ mode: DisplayMode) -> Bool {
    mode.isVariable == variable && abs(mode.refreshRate - rate) <= Self.tolerance
  }
}

/// The monitor's Dual Resolution setting, named as in AOC's manual. Only button
/// 2 on the monitor or its menu changes it.
enum DualResolutionOption: String {
  case uhd160 = "UHD 160Hz"
  case fhd320 = "FHD 320Hz"
}

/// Tells the monitor's Dual Resolution option from the mode list alone: on
/// UHD 160Hz macOS lists no rate above 160 Hz, and on FHD 320Hz it lists
/// 320 Hz modes, so a 320 Hz mode means FHD 320Hz. The mode lists recorded on
/// both options are in docs/investigations/2026-12-21-monitor-modes.md.
func isOnFHD320Hz(_ modes: [DisplayMode]) -> Bool {
  modes.contains { abs($0.refreshRate - 320) <= RefreshRequest.tolerance }
}

enum Preset: String, CaseIterable {
  case work, play, watch, fps

  var hdr: Bool { self == .play || self == .watch }

  /// A Variable mode must also reach 160 Hz: some geometries have a second
  /// Variable mode with a lower highest rate, and that one is never a match.
  var refresh: RefreshRequest {
    switch self {
    case .work, .watch: return RefreshRequest(variable: false, rate: 160)
    case .play: return RefreshRequest(variable: true, rate: 160)
    case .fps: return RefreshRequest(variable: false, rate: 320)
    }
  }

  /// The geometry the preset selects, or nil to keep the current one.
  var geometry: Geometry? {
    self == .fps
      ? Geometry(logicalWidth: 1920, logicalHeight: 1080, pixelWidth: 1920, pixelHeight: 1080)
      : nil
  }

  var dualResolution: DualResolutionOption { self == .fps ? .fhd320 : .uhd160 }

  /// The preset whose HDR state, refresh mode and geometry all match, or nil.
  static func matching(hdr: Bool, mode: DisplayMode) -> Preset? {
    allCases.first {
      $0.hdr == hdr && $0.refresh.matches(mode) && ($0.geometry.map { $0 == mode.geometry } ?? true)
    }
  }
}

enum ModeChoice: Equatable {
  case keep
  case change(to: DisplayMode)
}

enum ModeChoiceError: Error, Equatable {
  /// The list shows the monitor on another Dual Resolution option than the
  /// preset needs. Only a person at the monitor can change that.
  case wrongOption(needed: DualResolutionOption)
  case noCandidate
  case ambiguous([Int32])
}

/// Chooses the mode for `preset`, at the preset's geometry or else at the
/// current one. The current mode is kept when it qualifies. Otherwise exactly
/// one mode must qualify: the command never falls back to another rate, size
/// or scaling.
func chooseMode(
  for preset: Preset, current: DisplayMode, in modes: [DisplayMode]
) -> Result<ModeChoice, ModeChoiceError> {
  guard isOnFHD320Hz(modes) == (preset.dualResolution == .fhd320) else {
    return .failure(.wrongOption(needed: preset.dualResolution))
  }
  let geometry = preset.geometry ?? current.geometry
  func qualifies(_ mode: DisplayMode) -> Bool {
    mode.isUsableForDesktop && mode.geometry == geometry && preset.refresh.matches(mode)
  }
  if qualifies(current) { return .success(.keep) }
  let candidates = modes.filter(qualifies)
  switch candidates.count {
  case 1: return .success(.change(to: candidates[0]))
  case 0: return .failure(.noCandidate)
  default: return .failure(.ambiguous(candidates.map(\.number).sorted()))
  }
}
