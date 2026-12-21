// Tests the choice of a display mode in packages/monitor/modes.swift. It
// doesn't need a display or a test framework. Run it from the repository root:
//
//   xcrun swiftc packages/monitor/modes.swift tests/monitor-modes-test.swift -o /tmp/monitor-modes-test
//   /tmp/monitor-modes-test
//
// It prints each failed case and exits with 1 when any case fails.
import Foundation

// The AOC U27G4XM's mode list on its UHD 160Hz option, copied from
// docs/investigations/2026-12-21-monitor-modes.md. Its traps are why the test
// uses it: each geometry lists a fixed and a Variable mode at 160 Hz, six
// geometries have a second Variable mode with a lower highest rate, and five
// have no 160 Hz mode.
//
// Each line gives the logical size, the pixel size, and number:rate for each
// mode. V marks a Variable mode, x a mode that isn't usable for the desktop,
// and m a mode that only MonitorPanel lists. The command can't select an m
// mode, so the parser leaves it out, as main.swift does.
let uhd160ModeList = """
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
"""

// The same monitor's mode list on its FHD 320Hz option, copied from the same
// report and in the same format. Its traps for fps: at 1920 x 1080 1x,
// Variable mode 94 also reports 320 Hz and comes before fixed mode 95, and
// fixed 320 Hz mode 21 has the same 1920 x 1080 pixels at 960 x 540 HiDPI.
let fhd320ModeList = """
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
"""

func parseModeList(_ text: String) -> [DisplayMode] {
  func size(_ field: Substring) -> (Int, Int) {
    let parts = field.split(separator: "x").compactMap { Int($0) }
    guard parts.count == 2 else { fatalError("bad size '\(field)'") }
    return (parts[0], parts[1])
  }
  var modes: [DisplayMode] = []
  for line in text.split(separator: "\n") {
    let fields = line.split(separator: " ")
    let (logicalWidth, logicalHeight) = size(fields[0])
    let (pixelWidth, pixelHeight) = size(fields[1])
    let geometry = Geometry(
      logicalWidth: logicalWidth, logicalHeight: logicalHeight,
      pixelWidth: pixelWidth, pixelHeight: pixelHeight)
    for token in fields.dropFirst(2) {
      let parts = token.split(separator: ":")
      let digits = parts.count == 2 ? parts[1].prefix(while: \.isNumber) : ""
      let marks = parts.count == 2 ? parts[1].dropFirst(digits.count) : ""
      guard let number = Int32(parts[0]), let rate = Double(digits),
        marks.allSatisfy({ "Vxm".contains($0) })
      else { fatalError("bad mode '\(token)'") }
      if marks.contains("m") { continue }
      modes.append(
        DisplayMode(
          number: number, geometry: geometry, refreshRate: rate,
          isVariable: marks.contains("V"), isUsableForDesktop: !marks.contains("x")))
    }
  }
  return modes
}

@main
struct MonitorModesTest {
  static func main() {
    let uhd160 = parseModeList(uhd160ModeList)
    let fhd320 = parseModeList(fhd320ModeList)
    var cases = 0
    var failures = 0

    func mode(_ number: Int32, in list: [DisplayMode]) -> DisplayMode {
      guard let found = list.first(where: { $0.number == number }) else {
        fatalError("no mode \(number) in the list")
      }
      return found
    }

    func expect(
      _ name: String, _ preset: Preset, current: Int32, in list: [DisplayMode],
      _ want: Result<ModeChoice, ModeChoiceError>
    ) {
      cases += 1
      let got = chooseMode(for: preset, current: mode(current, in: list), in: list)
      if got != want {
        failures += 1
        print("FAIL \(name)\n  got  \(got)\n  want \(want)")
      }
    }

    func expectName(_ name: String, hdr: Bool, mode number: Int32, in list: [DisplayMode], _ want: Preset?) {
      cases += 1
      let got = Preset.matching(hdr: hdr, mode: mode(number, in: list))
      if got != want {
        failures += 1
        print("FAIL \(name)\n  got  \(String(describing: got))\n  want \(String(describing: want))")
      }
    }

    func change(_ number: Int32, in list: [DisplayMode]) -> Result<ModeChoice, ModeChoiceError> {
      .success(.change(to: mode(number, in: list)))
    }

    // work and watch: fixed 160 Hz at the current geometry, never the Variable
    // mode beside it, which also reports 160 Hz.
    expect(
      "work selects fixed mode 152 when the current mode is Variable mode 149",
      .work, current: 149, in: uhd160, change(152, in: uhd160))
    expect(
      "watch selects fixed mode 152 when the current mode is Variable mode 149",
      .watch, current: 149, in: uhd160, change(152, in: uhd160))
    expect(
      "work selects fixed mode 1 over Variable mode 0, which is listed first, at 800 x 600 HiDPI",
      .work, current: 3, in: uhd160, change(1, in: uhd160))

    // play: the Variable mode that reaches 160 Hz at the current geometry.
    expect(
      "play selects Variable mode 149 when the current mode is fixed mode 152",
      .play, current: 152, in: uhd160, change(149, in: uhd160))
    for (fixed, variable) in [(17, 18), (46, 45), (65, 64), (66, 63), (150, 151), (204, 203)] as [(Int32, Int32)] {
      expect(
        "play selects Variable 160 Hz mode \(variable), not the slower Variable mode at the same geometry",
        .play, current: fixed, in: uhd160, change(variable, in: uhd160))
    }

    // The current mode is kept when it already qualifies.
    expect("work keeps mode 152", .work, current: 152, in: uhd160, .success(.keep))
    expect("play keeps mode 149", .play, current: 149, in: uhd160, .success(.keep))

    // No candidate, or two that nothing separates, is an error, never the
    // nearest rate or another scaling.
    expect(
      "work finds no mode at 1920 x 2160, whose modes reach 60 Hz",
      .work, current: 167, in: uhd160, .failure(.noCandidate))
    expect(
      "play finds no mode at 1280 x 1024, whose Variable mode reaches 75 Hz",
      .play, current: 90, in: uhd160, .failure(.noCandidate))
    expect(
      "work finds no mode at 512 x 384 HiDPI, whose 160 Hz modes aren't usable for the desktop",
      .work, current: 342, in: uhd160, .failure(.noCandidate))
    expect(
      "work doesn't select 1x mode 150 when the HiDPI geometry lacks its fixed 160 Hz mode",
      .work, current: 149, in: uhd160.filter { $0.number != 152 }, .failure(.noCandidate))
    let copyOf152 = DisplayMode(
      number: 999, geometry: mode(152, in: uhd160).geometry, refreshRate: 160,
      isVariable: false, isUsableForDesktop: true)
    expect(
      "work fails when two fixed 160 Hz modes share the current geometry",
      .work, current: 149, in: uhd160 + [copyOf152], .failure(.ambiguous([152, 999])))

    // fps: fixed 320 Hz at 1920 x 1080 with 1920 x 1080 pixels.
    expect(
      "fps selects fixed 320 Hz mode 95, not Variable mode 94, which also reports 320 Hz",
      .fps, current: 96, in: fhd320, change(95, in: fhd320))
    expect(
      "fps selects mode 95 at 1920 x 1080 1x from fixed 320 Hz mode 21 at another scaling",
      .fps, current: 21, in: fhd320, change(95, in: fhd320))
    expect("fps keeps mode 95", .fps, current: 95, in: fhd320, .success(.keep))
    expect(
      "fps finds no mode when 1920 x 1080 1x lacks its fixed 320 Hz mode",
      .fps, current: 96, in: fhd320.filter { $0.number != 95 }, .failure(.noCandidate))

    // The Dual Resolution option comes from the list: a 320 Hz mode means FHD 320Hz.
    expect(
      "fps on the UHD 160Hz list asks for FHD 320Hz",
      .fps, current: 152, in: uhd160, .failure(.wrongOption(needed: .fhd320)))
    expect(
      "work on the FHD 320Hz list asks for UHD 160Hz",
      .work, current: 95, in: fhd320, .failure(.wrongOption(needed: .uhd160)))

    // status names a mode only when HDR, the refresh mode and, for fps, the
    // geometry all match it.
    expectName("HDR off with fixed 160 Hz is work", hdr: false, mode: 152, in: uhd160, .work)
    expectName("HDR on with Variable 160 Hz is play", hdr: true, mode: 149, in: uhd160, .play)
    expectName("HDR on with fixed 160 Hz is watch", hdr: true, mode: 152, in: uhd160, .watch)
    expectName("HDR off with Variable 160 Hz is no mode", hdr: false, mode: 149, in: uhd160, nil)
    expectName("HDR off with fixed 144 Hz is no mode", hdr: false, mode: 154, in: uhd160, nil)
    expectName("HDR off with fixed 320 Hz at 1920 x 1080 1x is fps", hdr: false, mode: 95, in: fhd320, .fps)
    expectName("fixed 320 Hz at 960 x 540 HiDPI is no mode", hdr: false, mode: 21, in: fhd320, nil)

    print("\(cases) cases, \(failures) failed")
    exit(failures == 0 ? 0 : 1)
  }
}
