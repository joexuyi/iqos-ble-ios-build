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

    static func parse(_ frames: [Data]) -> DiagnosticData {
        var result = DiagnosticData()
        for bytes in frames {
            guard bytes.count >= 4 else { continue }
            let b = [UInt8](bytes)
            func findHeader(_ pattern: [UInt8]) -> Int? {
                guard b.count >= pattern.count else { return nil }
                var i = 0
                while i + pattern.count <= b.count {
                    if Array(b[i..<(i + pattern.count)]) == pattern { return i }
                    i += 1
                }
                return nil
            }
            if let i = findHeader([0x90, 0x22]) {
                // telemetry: marker 0x0101 follows the header; 8-byte blocks after
                guard b.count >= i + 6 else { continue }
                guard le16(b, i + 2) == 0x0101 else { continue }
                let lengthByte = Int(b[i + 1]) // 0x22 = 34 → (34-2)/8 = 4 blocks
                let blockCount = max(0, (lengthByte - 2) / 8)
                guard b.count >= i + 4 + blockCount * 8 else { continue }
                for k in 0..<blockCount {
                    let o = i + 4 + k * 8
                    let value = le16(b, o)
                    let tag = b[o + 7]
                    if tag == 0x8E { result.totalPuffs = value }
                    if tag == 0x17 { result.daysUsed = value }
                }
            } else if let i = findHeader([0x80, 0x02]) {
                guard b.count >= i + 6 else { continue }
                result.daysUsed = le16(b, i + 2)
            } else if let i = findHeader([0x88, 0x21]) {
                guard b.count >= i + 7 else { continue }
                result.batteryVoltage = Float(le16(b, i + 3)) / 1000.0
            }
        }
        return result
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
        guard let i = headerIndex(b, [0x88, 0x00]), b.count >= i + 10 else {
            throw ParseError.header("固件帧", Array(b))
        }
        return "v\(b[i+4]).\(b[i+5]).\(b[i+6]).\(b[i+7])"
    }

    static func productNumber(_ d: Data, holder: Bool) throws -> String {
        let b = [UInt8](d)
        guard let i = headerIndex(b, [0x88, 0x03]), b.count >= i + 5 else {
            throw ParseError.header("产品号帧", Array(b))
        }
        let end = b.count > 0 && b.last == 0xAA ? b.count - 1 : b.count
        let payload: [UInt8] = Array(b[(i+2)..<end])
        return payload.map { byte in
            (byte >= 0x20 && byte < 0x7F) ? Character(UnicodeScalar(byte)) : "."
        }.map(String.init).joined()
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
