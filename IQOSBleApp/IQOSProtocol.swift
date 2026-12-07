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
    static let loadTelemetry: [UInt8] = [0x00, 0xC9, 0x10, 0x02, 0x01, 0x01, 0x75, 0xD6]
    static let loadTimestamp: [UInt8] = [0x00, 0xC0, 0x10, 0x02, 0x00, 0x04, 0x38, 0xEF]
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

// MARK: - Response frame matching

/// 设备会主动推送遥测/电量通知，request() 不能简单地取"下一条通知"。
/// 用命令对应的响应帧头（bytes[2...]）过滤，跳过无关帧。
enum ResponseFrame {
    static func pattern(for command: [UInt8]) -> [UInt8]? {
        if command == Cmd.loadBrightness { return [0x86, 0x23] }
        if command == Cmd.loadTelemetry { return [0x90, 0x22] }
        if command == Cmd.loadTimestamp { return [0x80, 0x02] }
        if command == Cmd.loadBatteryVoltage { return [0x88, 0x21] }
        if command == Cmd.loadStickFirmware || command == Cmd.loadHolderFirmware { return [0x88, 0x00] }
        if command == Cmd.loadProductNumber || command == Cmd.loadHolderProductNumber { return [0x88, 0x03] }
        if command == Cmd.loadVibrationSettings { return [0x84, 0x23] }
        if command == Cmd.loadFlexPuff { return [0x85, 0x22] }
        if command == Cmd.loadFlexBattery { return [0x84, 0x25] }
        if command == Cmd.loadPauseMode { return [0x87, 0x24, 0x02] }
        if command == Cmd.loadAutoStart { return [0x87, 0x24, 0x01] }
        return nil
    }

    /// Search the entire frame for the command header. Different firmware /
    /// models place the channel byte at a different offset, so a fixed position
    /// check drops valid responses. Sliding-window match handles all offsets.
    static func matches(_ frame: [UInt8], pattern: [UInt8]) -> Bool {
        guard !pattern.isEmpty, frame.count >= pattern.count else { return false }
        var i = 0
        while i + pattern.count <= frame.count {
            if Array(frame[i..<(i + pattern.count)]) == pattern { return true }
            i += 1
        }
        return false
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

    /// 真机帧结构（IQOS 4.1M / v145.6.0）：
    ///   [0]=0x00  [1]=地址(0xC0/0x08)  [2]=命令(0x90/0x80/0x88/0xB0...)
    ///   [3]=payload 长度  [4..4+len]=payload  [末尾]=校验
    /// 观测到的真实帧：
    ///   遥测 00 C0 90 0A 00 04 DA 07 01 01 34 4D D9 1F 97 A3
    ///   时间戳 / 使用天数、电量电压同理。
    /// 由于字段布局随固件变化，这里用「已知 tag 扫描 + 位置推断」双策略，
    /// 全部原始帧仍会显示在 App 的「原始响应帧」区，便于进一步校准。
    static func parse(_ frames: [Data]) -> DiagnosticData {
        var result = DiagnosticData()
        for bytes in frames {
            let b = [UInt8](bytes)
            guard b.count >= 5 else { continue }

            // 策略 1：滑动窗口找 8 字节遥测块（value u16 @ block[0..1], tag @ block[7]）
            // 兼容旧版 tag 0x8E=累计抽吸、0x17=使用天数
            if b.count >= 12 {
                var o = 0
                while o + 8 <= b.count {
                    let tag = b[o + 7]
                    if tag == 0x8E { result.totalPuffs = le16(b, o) }
                    if tag == 0x17 { result.daysUsed = le16(b, o) }
                    o += 1
                }
            }

            // 策略 2：按新固件帧结构解析
            // [2]=命令码, [3]=长度, payload 从 byte 4 开始
            let cmd = b[2]
            let declaredLen = Int(b[3])
            let payloadEnd = min(b.count, 4 + declaredLen)
            guard payloadEnd > 4 else { continue }
            let payload = Array(b[4..<payloadEnd])

            switch cmd {
            case 0x90:
                // 遥测帧：payload 内找 0x0101 标记，其后为 8 字节块
                if let marker = findBytePair(payload, 0x01, 0x01) {
                    var o = marker + 2
                    while o + 8 <= payload.count {
                        let value = le16(payload, o)
                        let tag = payload[o + 7]
                        if tag == 0x8E { result.totalPuffs = value }
                        if tag == 0x17 { result.daysUsed = value }
                        o += 8
                    }
                    // 真机样本 payload = 00 04 DA 07 01 01 34 4D D9 1F
                    // marker 前的 u16 常为抽吸数，marker 后为其它计数器
                    if marker >= 2 && result.totalPuffs == nil {
                        result.totalPuffs = le16(payload, marker - 2)
                    }
                } else if payload.count >= 2 {
                    // 无标记时取 payload 头部 u16 作为抽吸数候选
                    if result.totalPuffs == nil { result.totalPuffs = le16(payload, 0) }
                }
            case 0x80:
                // 时间戳帧：payload 头两个字节为使用天数（u16 LE）
                if payload.count >= 2 { result.daysUsed = le16(payload, 0) }
            case 0x88:
                // 电量电压帧：payload 内找 u16 mV（典型 3000~4500）
                for i in 0..<(payload.count - 1) {
                    let mv = le16(payload, i)
                    if mv >= 2500 && mv <= 5000 {
                        result.batteryVoltage = Float(mv) / 1000.0
                        break
                    }
                }
            default:
                break
            }
        }
        return result
    }

    private static func findBytePair(_ bytes: [UInt8], _ a: UInt8, _ b: UInt8) -> Int? {
        guard bytes.count >= 2 else { return nil }
        var i = 0
        while i + 1 < bytes.count {
            if bytes[i] == a && bytes[i + 1] == b { return i }
            i += 1
        }
        return nil
    }
}

/// 响应帧的 bytes[2..4] 是真正的命令标识；bytes[1] 是通道字节
/// （0xC0=stick/直连、0x08=holder、0x90=Flex），会随机型/固件变化，不能写死。
enum SimpleParser {
    /// Locate a command header anywhere in the frame and return its index.
    /// Payload fields are read relative to the header, tolerant of channel-byte
    /// offsets that vary across firmware/models.
    private static func headerIndex(_ b: [UInt8], _ pattern: [UInt8]) -> Int? {
        guard !pattern.isEmpty, b.count >= pattern.count else { return nil }
        var i = 0
        while i + pattern.count <= b.count {
            if Array(b[i..<(i + pattern.count)]) == pattern { return i }
            i += 1
        }
        return nil
    }

    /// 从帧中提取所有可打印 ASCII 串（长度 >= 3），用于产品号等字符串字段。
    private static func printableRuns(_ b: [UInt8], minLen: Int = 3) -> [String] {
        var runs: [String] = []
        var current = ""
        for byte in b {
            if byte >= 0x20 && byte < 0x7F {
                current.append(Character(UnicodeScalar(byte)))
            } else {
                if current.count >= minLen { runs.append(current) }
                current = ""
            }
        }
        if current.count >= minLen { runs.append(current) }
        return runs
    }

    static func brightness(_ d: Data) throws -> Bool {
        let b = [UInt8](d)
        guard let i = headerIndex(b, [0x86, 0x23]), b.count >= i + 5 else {
            throw ParseError.header("亮度帧", Array(b))
        }
        let v = b[i + 2]
        if v == 0x64 { return true }   // high
        if v == 0x1E { return false }  // low
        throw ParseError.unknown("亮度 \(v)")
    }

    static func firmware(_ d: Data, holder: Bool) throws -> String {
        let b = [UInt8](d)
        // 经典格式：header [0x88,0x00]，版本在 header 后 +4..+7
        if let i = headerIndex(b, [0x88, 0x00]), b.count >= i + 8 {
            return "v\(b[i+4]).\(b[i+5]).\(b[i+6]).\(b[i+7])"
        }
        // 新固件 [00][addr][cmd][len][payload]，cmd=0x88 且 payload 内出现 >=4 个
        // 连续小数值（版本字节通常 0..30）时，取该段为版本
        if b.count >= 6 && b[2] == 0x88 {
            let end = min(b.count, 4 + Int(b[3]))
            if end > 4 {
                var run: [UInt8] = []
                var best: [UInt8] = []
                for j in 4..<end {
                    if b[j] <= 0x1E { run.append(b[j]) } else { run = [] }
                    if run.count > best.count { best = run }
                }
                if best.count >= 4 {
                    return "v\(best[0]).\(best[1]).\(best[2]).\(best[3])"
                }
            }
        }
        throw ParseError.header("固件帧", Array(b))
    }

    static func productNumber(_ d: Data, holder: Bool) throws -> String {
        let b = [UInt8](d)
        if let i = headerIndex(b, [0x88, 0x03]), b.count >= i + 5 {
            let end = b.count > 0 && b.last == 0xAA ? b.count - 1 : b.count
            let payload: [UInt8] = Array(b[(i+2)..<end])
            let text = payload.map { byte in
                (byte >= 0x20 && byte < 0x7F) ? Character(UnicodeScalar(byte)) : "."
            }.map(String.init).joined()
            if text.contains(where: { $0 != "." }) { return text }
        }
        // 新固件：整帧里找可打印串（产品号如 A3xxxxxxx）
        if let run = printableRuns(b).first(where: { $0.count >= 6 }) {
            return run
        }
        throw ParseError.header("产品号帧", Array(b))
    }

    static func flexPuff(_ d: Data) throws -> Bool {
        let b = [UInt8](d)
        guard let i = headerIndex(b, [0x85, 0x22]), b.count >= i + 6 else {
            throw ParseError.header("FlexPuff 帧", Array(b))
        }
        let v = b[i + 3]
        if v == 0x01 { return true }
        if v == 0x00 { return false }
        throw ParseError.unknown("FlexPuff \(v)")
    }

    static func autoStart(_ d: Data) throws -> Bool {
        let b = [UInt8](d)
        guard let i = headerIndex(b, [0x87, 0x24]), b.count >= i + 6 else {
            throw ParseError.header("AutoStart 帧", Array(b))
        }
        // 子类型 0x01 = autoStart, 0x02 = pauseMode；值在子类型之后
        let v = b[i + 3]
        if v == 0x01 { return true }
        if v == 0x00 { return false }
        throw ParseError.unknown("AutoStart \(v)")
    }

    static func flexBattery(_ d: Data) throws -> Bool {
        let b = [UInt8](d)
        guard let i = headerIndex(b, [0x84, 0x25]), b.count >= i + 5 else {
            throw ParseError.header("FlexBattery 帧", Array(b))
        }
        let v = b[i + 2]
        if v == 0x01 { return true }  // eco
        if v == 0x00 { return false } // performance
        throw ParseError.unknown("FlexBattery \(v)")
    }

    static func vibration(_ d: Data) throws -> (heating: Bool, starting: Bool, puffEnd: Bool, manualEnd: Bool) {
        let b = [UInt8](d)
        guard let i = headerIndex(b, [0x84, 0x23]), b.count >= i + 8 else {
            throw ParseError.header("振动帧", Array(b))
        }
        return (
            heating: (b[i+4] & 0x01) != 0,
            starting: (b[i+4] & 0x10) != 0,
            puffEnd: (b[i+5] & 0x01) != 0,
            manualEnd: (b[i+5] & 0x10) != 0
        )
    }
}

extension Data {
    var hexString: String { map { String(format: "%02X", Int($0)) }.joined(separator: " ") }
}
