import Foundation
import CoreBluetooth

// MARK: - GATT UUIDs

enum GATT {
    static let deviceInfoService = CBUUID(string: "180A")
    static let coreService = CBUUID(string: "daebb240-b041-11e4-9e45-0002a5d5c51b")
    static let batteryCharacteristic = CBUUID(string: "f8a54120-b041-11e4-9be7-0002a5d5c51b")
    static let scpControlCharacteristic = CBUUID(string: "e16c6e20-b041-11e4-a4c3-0002a5d5c51b")

    static let modelNumber = CBUUID(string: "2A24")
    static let serialNumber = CBUUID(string: "2A25")
    static let softwareRevision = CBUUID(string: "2A28")
    static let manufacturerName = CBUUID(string: "2A29")
}

// MARK: - Device model

enum DeviceModel: String, CaseIterable {
    case ilumaOne
    case iluma
    case ilumaPrime
    case ilumaIOne
    case ilumaI
    case ilumaIPrime
    case unknown

    static func from(localName: String?) -> DeviceModel {
        guard let name = localName else { return .unknown }
        let n = name.trimmingCharacters(in: .whitespaces).uppercased()
        if n.contains("ILUMA I PRIME") { return .ilumaIPrime }
        if n.contains("ILUMA I ONE") { return .ilumaIOne }
        if n.contains("ILUMA I") { return .ilumaI }
        if n.contains("ILUMA PRIME") { return .ilumaPrime }
        if n.contains("ILUMA ONE") { return .ilumaOne }
        if n.contains("ILUMA") { return .iluma }
        return .unknown
    }

    var supportsHolderFeatures: Bool {
        switch self {
        case .iluma, .ilumaPrime, .ilumaI, .ilumaIPrime: return true
        default: return false
        }
    }
    var supportsFlex: Bool { self == .ilumaI || self == .ilumaIPrime }
    var supportsSmartGesture: Bool {
        switch self {
        case .iluma, .ilumaPrime, .ilumaI, .ilumaIOne, .ilumaIPrime: return true
        default: return false
        }
    }
    var supportsAutoStart: Bool {
        switch self {
        case .ilumaI, .ilumaIOne, .ilumaIPrime: return true
        default: return false
        }
    }
}

// MARK: - Commands (captured from the reference implementation)

enum Cmd {
    // Diagnostics
    // 注意：尾字节是 CRC-8（poly 0x07，覆盖 bytes[2..n-2]）。Rust 上游这两条常量
    // 的尾字节写错了（0xD6 / 0xEF），设备 CRC 校验不过会静默丢弃整条命令，
    // 所以诊断一直超时。这里已按同一算法重算：0x2C / 0xE2。
    static let loadTelemetry: [UInt8] = [0x00, 0xC9, 0x10, 0x02, 0x01, 0x01, 0x75, 0x2C]
    static let loadTimestamp: [UInt8] = [0x00, 0xC0, 0x10, 0x02, 0x00, 0x04, 0x38, 0xE2]
    static let loadBatteryVoltage: [UInt8] = [0x00, 0xC0, 0x00, 0x21, 0xE7]
    static let diagnosisSequence: [[UInt8]] = [
        loadTelemetry, loadTimestamp, loadTelemetry, loadBatteryVoltage,
    ]

    // Brightness
    static let loadBrightness: [UInt8] = [0x00, 0xC0, 0x02, 0x23, 0xC3]
    static let setBrightnessHigh: [[UInt8]] = [
        [0x00, 0xC0, 0x46, 0x23, 0x64, 0x00, 0x00, 0x00, 0x4F],
        [0x00, 0xC0, 0x02, 0x23, 0xC3],
        [0x00, 0xC9, 0x44, 0x24, 0x64, 0x00, 0x00, 0x00, 0x34],
    ]
    static let setBrightnessLow: [[UInt8]] = [
        [0x00, 0xC0, 0x46, 0x23, 0x1E, 0x00, 0x00, 0x00, 0xE1],
        [0x00, 0xC0, 0x02, 0x23, 0xC3],
        [0x00, 0xC9, 0x44, 0x24, 0x1E, 0x00, 0x00, 0x00, 0x9A],
    ]

    // Lock
    static let lockSequence: [[UInt8]] = [
        [0x00, 0xC9, 0x44, 0x04, 0x02, 0xFF, 0x00, 0x00, 0x5A],
        [0x00, 0xC9, 0x00, 0x04, 0x1C],
        [0x00, 0xC0, 0x01, 0x00, 0xF6],
    ]
    static let unlockSequence: [[UInt8]] = [
        [0x00, 0xC9, 0x44, 0x04, 0x00, 0x00, 0x00, 0x00, 0x5D],
        [0x00, 0xC9, 0x00, 0x04, 0x1C],
        [0x00, 0xC0, 0x01, 0x00, 0xF6],
    ]

    // Vibration / find my
    static let loadVibrationSettings: [UInt8] = [0x00, 0xC9, 0x00, 0x23, 0xE9]
    static let vibrateStart: [UInt8] = [0x00, 0xC0, 0x45, 0x22, 0x01, 0x1E, 0x00, 0x00, 0xC3]
    static let vibrateStop: [UInt8] = [0x00, 0xC0, 0x45, 0x22, 0x00, 0x1E, 0x00, 0x00, 0xD5]

    // Firmware / product number
    static let loadStickFirmware: [UInt8] = [0x00, 0xC0, 0x00, 0x00, 0x00, 0x00, 0x00]
    static let loadHolderFirmware: [UInt8] = [0x00, 0xC9, 0x00, 0x00, 0x00, 0x00, 0x00]
    static let loadProductNumber: [UInt8] = [0x00, 0xC0, 0x00, 0x03, 0x09]
    static let loadHolderProductNumber: [UInt8] = [0x00, 0xC9, 0x00, 0x03, 0x09]

    // FlexPuff
    static let loadFlexPuff: [UInt8] = [0x00, 0xD2, 0x05, 0x22, 0x03, 0x00, 0x00, 0x00, 0x17]
    static let flexPuffEnable: [UInt8] = [0x00, 0xD2, 0x45, 0x22, 0x03, 0x01, 0x00, 0x00, 0x0A]
    static let flexPuffDisable: [UInt8] = [0x00, 0xD2, 0x45, 0x22, 0x03, 0x00, 0x00, 0x00, 0x0A]

    // FlexBattery / pause mode
    static let loadFlexBattery: [UInt8] = [0x00, 0xC9, 0x00, 0x25, 0xFB]
    static let loadPauseMode: [UInt8] = [0x00, 0xC9, 0x07, 0x24, 0x02, 0x00, 0x00, 0x00, 0x18]
    static let flexBatteryEco: [UInt8] = [0x00, 0xC9, 0x44, 0x25, 0x01, 0x00, 0x00, 0x00, 0x4D]
    static let flexBatteryPerformance: [UInt8] = [0x00, 0xC9, 0x44, 0x25, 0x00, 0x00, 0x00, 0x00, 0x5B]
    static let pauseModeEnable: [UInt8] = [0x00, 0xC9, 0x47, 0x24, 0x02, 0x01, 0x00, 0x00, 0x05]
    static let pauseModeDisable: [UInt8] = [0x00, 0xC9, 0x47, 0x24, 0x02, 0x00, 0x00, 0x00, 0x6E]

    // Gestures
    static let smartGestureEnable: [UInt8] = [0x00, 0xC9, 0x47, 0x24, 0x04, 0x01, 0x00, 0x00, 0x3C]
    static let smartGestureDisable: [UInt8] = [0x00, 0xC9, 0x47, 0x24, 0x04, 0x00, 0x00, 0x00, 0x57]
    static let autoStartEnable: [UInt8] = [0x00, 0xC9, 0x47, 0x24, 0x01, 0x01, 0x00, 0x00, 0x3F]
    static let autoStartDisable: [UInt8] = [0x00, 0xC9, 0x47, 0x24, 0x01, 0x00, 0x00, 0x00, 0x54]
    static let loadAutoStart: [UInt8] = [0x00, 0xC9, 0x07, 0x24, 0x01, 0x00, 0x00, 0x00, 0x22]
}

// MARK: - SCP 帧（真机实测结构，CRC 逐字节验证）

/// 真机固件（ILUMA i ONE / v145.6.0）的实际帧格式：
///
///     [0]      0x00  帧头
///     [1]      地址  0xC0 = 机身 / 0xC9 = 转发 / 0x08 = 加热棒
///     [2]      命令码（读类响应会多一个 0x20：0x86→0xA6，0x88→0xA8，0x90→0xB0）
///     [3]      类型（区分同一基码下的不同功能）
///     [4..n-2] 载荷
///     [n-1]    CRC-8（poly 0x07，覆盖 bytes[2..n-2]）
///
/// 实测样本，全部通过校验：
///     00 08 E4 24 02 00 00 00 C2
///     00 C0 A6 23 02 00 00 00 CF
///     00 C0 46 23 1E 00 00 00 E1
struct SCPFrame {
    let bytes: [UInt8]

    init?(_ data: Data) {
        let b = [UInt8](data)
        guard b.count >= 5, b[0] == 0x00 else { return nil }
        guard SCPFrame.crc8(Array(b[2..<(b.count - 1)])) == b[b.count - 1] else { return nil }
        bytes = b
    }

    var address: UInt8 { bytes[1] }
    var command: UInt8 { bytes[2] }
    var type: UInt8 { bytes[3] }
    var payload: [UInt8] { Array(bytes[4..<(bytes.count - 1)]) }

    /// 命令基码：清掉 bit7（响应标志）和 bit5（新固件偏移）。
    /// 0xA6→0x06、0xB0→0x10、0xA8→0x08、0xE6→0x46，新旧固件因此共用一个判据。
    var base: UInt8 { bytes[2] & 0x5F }

    var hex: String { bytes.map { String(format: "%02X", Int($0)) }.joined(separator: " ") }

    var summary: String {
        String(
            format: "cmd 0x%02X base 0x%02X type 0x%02X payload %d",
            Int(command), Int(base), Int(type), payload.count
        )
    }

    static func crc8(_ data: [UInt8]) -> UInt8 {
        var crc: UInt16 = 0
        for byte in data {
            crc ^= UInt16(byte)
            for _ in 0..<8 {
                crc = (crc & 0x80) != 0 ? ((crc << 1) ^ 0x07) & 0xFF : (crc << 1) & 0xFF
            }
        }
        return UInt8(crc)
    }

    /// 重算命令的尾校验字节。设备校验不过会静默丢帧，所以发送前兜一道，
    /// 避免命令常量里写错一个字节就整条功能失效。
    static func normalize(_ command: [UInt8]) -> [UInt8] {
        guard command.count >= 5 else { return command }
        var out = command
        out[out.count - 1] = crc8(Array(out[2..<(out.count - 1)]))
        return out
    }
}

/// 请求 → 期望响应。读类命令的响应码与请求码不同（读亮度 0x02 → 响应 0x86 / 0xA6），
/// 写类命令的响应码 = 请求码 | 0xA0（基码不变，如 0x46→0xE6）。
struct ResponseKey {
    let base: UInt8
    let type: UInt8

    static func forCommand(_ command: [UInt8]) -> ResponseKey? {
        guard command.count >= 4 else { return nil }
        let address = command[1]
        let cmd = command[2]
        let type = command[3]

        switch (cmd, type) {
        case (0x02, 0x23): return ResponseKey(base: 0x06, type: 0x23)   // 读亮度
        case (0x10, 0x02):
            // 0xC9 = 遥测（抽吸数 / 使用天数），0xC0 = 使用天数
            return address == 0xC9
                ? ResponseKey(base: 0x10, type: 0x22)
                : ResponseKey(base: 0x00, type: 0x02)
        case (0x00, 0x00): return ResponseKey(base: 0x08, type: 0x00)   // 固件版本
        case (0x00, 0x03): return ResponseKey(base: 0x08, type: 0x03)   // 产品号
        case (0x00, 0x21): return ResponseKey(base: 0x08, type: 0x21)   // 电池电压
        case (0x00, 0x23): return ResponseKey(base: 0x04, type: 0x23)   // 振动设置
        case (0x00, 0x25): return ResponseKey(base: 0x04, type: 0x25)   // FlexBattery
        case (0x05, 0x22): return ResponseKey(base: 0x05, type: 0x22)   // FlexPuff
        case (0x07, 0x24): return ResponseKey(base: 0x07, type: 0x24)   // 暂停模式 / 自动启动
        default:
            // 写类命令只回 ACK：0x44→0xE4、0x45→0xE5、0x46→0xE6、0x47→0xE7
            return ResponseKey(base: cmd & 0x5F, type: type)
        }
    }
}

// MARK: - Parsers

enum ParseError: LocalizedError {
    case tooShort(String)
    case header(String, [UInt8])
    case unknown(String)
    var errorDescription: String? {
        switch self {
        case .tooShort(let s): return "帧太短: \(s)"
        case .header(let s, let actual):
            let hex = actual.prefix(10).map { String(format: "%02X", Int($0)) }.joined(separator: " ")
            return "帧头不匹配: \(s)｜实际收到: \(hex)"
        case .unknown(let s): return "未知值: \(s)"
        }
    }
}

struct DiagnosticData {
    var totalPuffs: UInt16?
    var daysUsed: UInt16?
    var batteryVoltage: Float?   // volts
}

enum DiagnosticsParser {
    /// Read a little-endian UInt16 at the given offset.
    static func le16(_ bytes: [UInt8], _ offset: Int) -> UInt16 {
        UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
    }

    static func parse(_ frames: [Data]) -> DiagnosticData {
        var result = DiagnosticData()
        for data in frames {
            guard let frame = SCPFrame(data) else { continue }
            let p = frame.payload
            switch frame.base {
            case 0x10:
                parseTelemetry(frame, into: &result)
            case 0x00:
                // 时间戳帧：载荷前两字节为使用天数（u16 LE）
                if p.count >= 2 { result.daysUsed = le16(p, 0) }
            case 0x08:
                parseHolderFrame(frame, into: &result)
            default:
                // 基码本身也可能随固件漂移：带 01 01 标记的长帧一律按遥测解析
                if p.count >= 18, findPair(p, 0x01, 0x01) != nil {
                    parseTelemetry(frame, into: &result)
                }
            }
        }
        return result
    }

    /// 遥测：载荷内的 8 字节块，值 = 块内 +4 的 u16 LE，标签 = 块内 +7。
    /// 旧固件标签 0x8E = 累计抽吸、0x17 = 使用天数；块数按实际载荷长度推导，
    /// 不再依赖会漂移的类型字节（旧固件为 0x22，新固件会变成别的值）。
    private static func parseTelemetry(_ frame: SCPFrame, into result: inout DiagnosticData) {
        let p = frame.payload
        guard p.count >= 4 else { return }

        var start = 0
        if !(p[0] == 0x01 && p[1] == 0x01) {
            if let marker = findPair(p, 0x01, 0x01) {
                start = marker + 2
            } else {
                scanTags(p, into: &result)
                return
            }
        } else {
            start = 2
        }

        var offset = start
        while offset + 8 <= p.count {
            let value = le16(p, offset + 4)
            let tag = p[offset + 7]
            if tag == 0x8E { result.totalPuffs = value }
            if tag == 0x17 { result.daysUsed = value }
            offset += 8
        }

        if result.totalPuffs == nil || result.daysUsed == nil {
            scanTags(p, into: &result)
        }
    }

    /// 标签位在块内第 8 字节，值为标签前 3 字节处的小端 u16（块内 +4）。
    private static func scanTags(_ p: [UInt8], into result: inout DiagnosticData) {
        guard p.count >= 4 else { return }
        for index in 3..<p.count {
            if p[index] == 0x8E, result.totalPuffs == nil { result.totalPuffs = le16(p, index - 3) }
            if p[index] == 0x17, result.daysUsed == nil { result.daysUsed = le16(p, index - 3) }
        }
    }

    /// 基码 0x08 下：type 0x21 是电池电压（载荷 [1..3] 为 mV），其余按内容推断。
    private static func parseHolderFrame(_ frame: SCPFrame, into result: inout DiagnosticData) {
        let p = frame.payload
        if frame.type == 0x21 || p.count >= 3 {
            guard p.count >= 3 else { return }
            let mv = le16(p, 1)
            if mv >= 2000 && mv <= 5000 {
                result.batteryVoltage = Float(mv) / 1000.0
                return
            }
            for i in 0..<(p.count - 1) {
                let candidate = le16(p, i)
                if candidate >= 3000 && candidate <= 4600 {
                    result.batteryVoltage = Float(candidate) / 1000.0
                    return
                }
            }
        }
    }

    private static func findPair(_ bytes: [UInt8], _ a: UInt8, _ b: UInt8) -> Int? {
        guard bytes.count >= 2 else { return nil }
        var i = 0
        while i + 1 < bytes.count {
            if bytes[i] == a && bytes[i + 1] == b { return i }
            i += 1
        }
        return nil
    }
}

/// 解析器统一基于 SCPFrame：按「基码 + 类型」定位。
/// 不再依赖会随固件漂移的原始帧头（旧固件 0x86，新固件 0xA6）。
enum SimpleParser {
    private static func frame(_ d: Data, expectedBase: UInt8, name: String) throws -> SCPFrame {
        guard let f = SCPFrame(d) else {
            throw ParseError.header("\(name)（CRC 校验失败）", [UInt8](d))
        }
        guard f.base == expectedBase else {
            throw ParseError.header(name, f.bytes)
        }
        return f
    }

    private static func printable(_ bytes: [UInt8]) -> String {
        bytes.map { byte in
            (byte >= 0x20 && byte < 0x7F) ? Character(UnicodeScalar(byte)) : "."
        }.map(String.init).joined()
    }

    /// 设备对"读设置"类命令只回统一状态码 `02 00 00 00`，不带真实取值。
    /// 实测：自动启动、振动设置、读取亮度的应答都是这个，不能当成"关闭"来显示。
    private static func isStatusAck(_ p: [UInt8]) -> Bool {
        p.count == 4 && p[0] == 0x02 && p[1] == 0x00 && p[2] == 0x00 && p[3] == 0x00
    }

    /// 从载荷中按优先级挑出 0/1 标志位。
    private static func flag(_ p: [UInt8], preference: [Int]) throws -> Bool {
        if isStatusAck(p) {
            throw ParseError.unknown("设备只回状态码 0x02，未返回该设置")
        }
        for index in preference where index < p.count {
            if p[index] == 0x01 { return true }
            if p[index] == 0x00 { return false }
        }
        let hex = p.map { String(format: "%02X", Int($0)) }.joined(separator: " ")
        throw ParseError.unknown("标志位 \(hex)")
    }

    /// 返回 true = 高亮度，false = 低亮度，nil = 设备只回了状态码（新固件的读亮度 ACK 不带亮度值）。
    static func brightness(_ d: Data) throws -> Bool? {
        let f = try frame(d, expectedBase: 0x06, name: "亮度帧")
        let v = f.payload.first ?? 0
        if v == 0x64 { return true }
        if v == 0x1E { return false }
        return nil
    }

    static func firmware(_ d: Data, holder: Bool) throws -> String {
        let f = try frame(d, expectedBase: 0x08, name: "固件帧")
        let p = f.payload
        // 旧格式：载荷 = [00 00 major minor patch year]
        if p.count >= 6, f.type == 0x00 || (p[0] == 0x00 && p[1] == 0x00) {
            return "v\(p[2]).\(p[3]).\(p[4]).\(p[5])"
        }
        // 类型变了就按内容推断：连续 4 个 0...30 的版本字节
        var run: [UInt8] = []
        var best: [UInt8] = []
        for byte in p {
            if byte <= 0x1E { run.append(byte) } else { run.removeAll() }
            if run.count > best.count { best = run }
        }
        if best.count >= 4 { return "v\(best[0]).\(best[1]).\(best[2]).\(best[3])" }
        throw ParseError.header("固件帧", f.bytes)
    }

    static func productNumber(_ d: Data, holder: Bool) throws -> String {
        let f = try frame(d, expectedBase: 0x08, name: "产品号帧")
        var payload = f.payload
        while payload.last == 0xAA || payload.last == 0x00 { payload.removeLast() }
        let text = printable(payload).trimmingCharacters(in: CharacterSet(charactersIn: "."))
        if text.count >= 4 { return text }
        throw ParseError.header("产品号帧", f.bytes)
    }

    static func flexPuff(_ d: Data) throws -> Bool {
        let f = try frame(d, expectedBase: 0x05, name: "FlexPuff 帧")
        return try flag(f.payload, preference: [1, 0])
    }

    static func autoStart(_ d: Data) throws -> Bool {
        let f = try frame(d, expectedBase: 0x07, name: "自动启动帧")
        return try flag(f.payload, preference: [1, 0])
    }

    static func flexBattery(_ d: Data) throws -> Bool {
        let f = try frame(d, expectedBase: 0x04, name: "FlexBattery 帧")
        return try flag(f.payload, preference: [0, 1])
    }

    static func vibration(_ d: Data) throws -> (heating: Bool, starting: Bool, puffEnd: Bool, manualEnd: Bool) {
        let f = try frame(d, expectedBase: 0x04, name: "振动帧")
        let p = f.payload
        if isStatusAck(p) {
            throw ParseError.unknown("设备只回状态码 0x02，未返回振动设置")
        }
        guard p.count >= 4 else { throw ParseError.header("振动帧", f.bytes) }
        return (
            heating: (p[2] & 0x01) != 0,
            starting: (p[2] & 0x10) != 0,
            puffEnd: (p[3] & 0x01) != 0,
            manualEnd: (p[3] & 0x10) != 0
        )
    }
}

extension Data {
    var hexString: String { map { String(format: "%02X", Int($0)) }.joined(separator: " ") }
}
