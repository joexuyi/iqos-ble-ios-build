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
    // 遥测 / 使用天数不再写死字节：上游（hauntedfail/iqos，Rust）那两条是 IQOS 3
    // 老协议的 0x10/0x02，本机固件根本没有这条命令；而且按官方 SDK 的帧头规则
    // 0x10 的含义是「E=4，后面 16 字节载荷」，实际只发了 2 字节，
    // 设备按帧长不符直接丢弃 —— 这才是「等待设备响应超时」的真正原因。
    // 现在改用官方 SDK 的 P4/ILUMA 命令号现场拼帧，见 SDKCommand / RawRead。
    static let loadBatteryVoltage: [UInt8] = [0x00, 0xC0, 0x00, 0x21, 0xE7]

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

// MARK: - 官方 SDK 帧编码（从 libiqos-core-multiplatform.so 逆出）

/// 一帧 = [00][地址][header0][header1][载荷 4×E][CRC8]
///   header0 = 0x40(写) | E<<2 | (cmd & 0x03)
///   header1 = (cmd >> 2) & 0x3F
///   E = 载荷长度 / 4（0 = 无载荷，1 = 4 字节参数）
///
/// 这个编码由 4 条真机已验证帧逐字节反推，全部能复现：
///   cmd 0x084 @0xC0            → 00 C0 00 21 E7   电池电压
///   cmd 0x08E @0xC0            → 00 C0 02 23 C3   读亮度
///   cmd 0x08C @0xC9            → 00 C9 00 23 E9   读振动
///   cmd 0x093 @0xC9 param 1    → 00 C9 07 24 01 00 00 00 22   读自动启动
enum SCPBuild {
    static func frame(cmd: UInt16, address: UInt8, param: UInt32? = nil, write: Bool = false) -> [UInt8] {
        let e: UInt8 = param == nil ? 0 : 1
        var out: [UInt8] = [
            0x00,
            address,
            (write ? 0x40 : 0x00) | (e << 2) | UInt8(cmd & 0x03),
            UInt8((cmd >> 2) & 0x3F),
        ]
        if let p = param {
            out += [
                UInt8(p & 0xFF), UInt8((p >> 8) & 0xFF),
                UInt8((p >> 16) & 0xFF), UInt8((p >> 24) & 0xFF),
            ]
        }
        out.append(0x00)                       // 占位，由 normalize 重算 CRC8
        return SCPFrame.normalize(out)
    }

    /// 载荷不是「参数」而是自定义字节（记录读取就是这种）时用这个。
    /// E 直接由载荷长度推出：4 字节 → E=1，对应 header0 的 0x04。
    static func frame(cmd: UInt16, address: UInt8, payload: [UInt8]) -> [UInt8] {
        let e = UInt8(max(0, min(3, payload.count / 4)))
        var out: [UInt8] = [
            0x00,
            address,
            (e << 2) | UInt8(cmd & 0x03),
            UInt8((cmd >> 2) & 0x3F),
        ]
        out += payload
        out.append(0x00)
        return SCPFrame.normalize(out)
    }
}

// MARK: - 记录存储（p4m3g2 / ILUMA One 的取数通道）

/// ILUMA i ONE 是 Mono 机型：加热棒和机身一体，`Get Holder Life Data` /
/// `Read extended holder Usage Data` 这类「分体 holder」命令会被设备用统一状态码
/// `02 00 00 00` 拒掉（实测：两条都是这个，和读设置时的 ACK 一模一样）。
///
/// 官方 App 在 p4m3g2 平台上取抽吸数据走的是「记录存储」接口：
///   cmd 0x00D，载荷 4 字节 = [记录类型][序号 lo][序号 hi][00]
/// 证据（libiqos-core-multiplatform.so，arm64）：
///   @0x2cb00 `scp_api_get_dev_p4m3g2_puff_data_record(index)`：
///        req = { 0x40, idx(u16) } → bl 0x1d44c
///   @0x1d44c 记录读取原语：w1 = 0xD0000 | param → cmd 0x00D，超时 1000ms
///   @0x163e0 载荷编码：out[0]=src[0]、out[1]=src[2]、out[2]=src[3]、out[3]=src[4]
///        → 载荷恰好 4 字节，E=1
/// 记录应答（@0x16418 / @0x19bc0）：payload[0] = 记录内容长度，payload[1...] = 内容，
/// 内容里 u16 序号在偏移 0（0x2cb00 会拿它跟请求的序号比对，不等就重试）。
enum RecordStore {
    static let command: UInt16 = 0x00D
    /// 抽吸记录的类型字节（0x2cb00 里写死的就是 0x40）
    static let puffType: UInt8 = 0x40
    /// 同一机制下另外几种记录类型（SDK @0x2252c/0x22600/0x226d4/0x227e0/0x22a54/0x22bb8）
    static let otherTypes: [UInt8] = [0x00, 0x01, 0x02, 0x04]

    static func frame(type: UInt8, index: UInt16, address: UInt8 = 0xC0) -> [UInt8] {
        SCPBuild.frame(
            cmd: command,
            address: address,
            payload: [type, UInt8(index & 0xFF), UInt8((index >> 8) & 0xFF), 0x00]
        )
    }

    static func describe(_ payload: [UInt8]) -> [String] {
        guard !payload.isEmpty else { return ["载荷为空"] }
        var out = [String(format: "声明长度 %d，实际 %d", Int(payload[0]), payload.count - 1)]
        let content = Array(payload.dropFirst())
        guard !content.isEmpty else { return out }
        if content.count >= 2 {
            out.append("序号 \(UInt16(content[0]) | (UInt16(content[1]) << 8))")
        }
        if content.count >= 6 { out.append("u32#1 \(RecordStore.u32(content, 2))") }
        if content.count >= 10 { out.append("u32#2 \(RecordStore.u32(content, 6))") }
        if content.count > 10 {
            out.append("尾部 \(PayloadScan.hex(Array(content.dropFirst(10))))")
        }
        return out
    }

    private static func u32(_ b: [UInt8], _ o: Int) -> UInt32 {
        UInt32(b[o]) | (UInt32(b[o + 1]) << 8) | (UInt32(b[o + 2]) << 16) | (UInt32(b[o + 3]) << 24)
    }
}

/// 命令号直接取自 libiqos-core-multiplatform.so 里 call_impl 的实参
/// （w1 = cmd<<16 | param），不是猜的：
///   "Get Holder Life Data"            @0x2347c → cmd 0x086, param 1
///   "Get Holder Battery Status"        @0x23adc → cmd 0x083, param 1
///   "Read extended holder Usage Data"  @0x24fe4 → cmd 0x08B, param 1
enum SDKCommand: UInt16 {
    case holderLifeData = 0x086
    case holderBatteryStatus = 0x083
    case extendedUsageData = 0x08B
}

/// 两条诊断读的候选帧链。顺序是「device 版优先」，因为官方 SDK 里同一命令号有两条路：
///
///   @0x2347c  Get Holder Life Data          → cmd 0x086, param 1   （分体 holder 版）
///   @0x2c068  模块封装（p4m3g2 / vespucci） → cmd 0x086, param 0   （整机 device 版）
///   @0x24fe4  Read extended holder Usage Data → cmd 0x08B, param 1
///   @0x2c2d4  模块封装                       → cmd 0x08B, param 0
///
/// ILUMA i ONE 是 Mono（一体机），param 1 的 holder 版实测被设备回 `02 00 00 00` 拒绝，
/// 上一版把这条拒绝当成「命中」就停了，压根没试过 param 0 —— 这是本次的核心修正。
/// 地址 0xC0（机身）/ 0xC9（转发）两种也都留着，拒绝就自动换下一条。
enum RawRead {
    static func chain(_ cmd: UInt16) -> [[UInt8]] {
        [
            SCPBuild.frame(cmd: cmd, address: 0xC0, param: 0),   // device 版 + 显式 0 参数
            SCPBuild.frame(cmd: cmd, address: 0xC0),             // device 版 + 无载荷（E=0）
            SCPBuild.frame(cmd: cmd, address: 0xC9, param: 0),
            SCPBuild.frame(cmd: cmd, address: 0xC0, param: 1),   // holder 版（已知被 Mono 拒）
            SCPBuild.frame(cmd: cmd, address: 0xC9, param: 1),
        ]
    }

    static let telemetry = chain(SDKCommand.holderLifeData.rawValue)
    static let usageDays = chain(SDKCommand.extendedUsageData.rawValue)
}

// MARK: - SCP 帧（两种帧族，均按真机字节反推并用 CRC 验证）

/// 设备实际使用两种帧：
///
/// **短帧**（控制/应答，9~19 字节）
///     [0]=00 [1]=地址 [2]=命令 [3]=类型 [4..n-2]=载荷 [n-1]=CRC8(poly 0x07, 覆盖 2..n-2)
///
/// **长帧**（应用帧，遥测等大载荷）
///     [0]=00 [1]=地址 [2]=命令 [3]=载荷长度 [4..len+3]=载荷 [末尾 2 字节]=CRC16
///     长度关系严格成立：4 + len + 2 == 总长度；
///     CRC16 = poly 0x755B、初值 0、小端（覆盖 2..len+3）。
///
/// 实测验证过的样本：
///     短帧 00 C0 88 00 16 00 91 06 00 0A AF C0 01 14 09 02 00 06 99   CRC8 OK
///     短帧 00 08 A4 23 02 00 00 00 9D                                 CRC8 OK
///     长帧 00 C0 90 0A 00 04 DA 07 01 01 34 4D D9 1F 97 A3            长度 4+10+2=16，CRC16=A397→97A3
///     长帧 00 08 B0 04 01 01 02 00 22 2A                              长度 4+4+2=10， CRC16=2A22→222A
///
/// 上一版只认短帧、用 CRC8 校验长帧，长帧必然校验失败被丢弃，
/// 所以遥测 / 时间戳永远「等不到响应」。
struct SCPFrame {
    enum Kind { case short, application }

    let bytes: [UInt8]
    let kind: Kind

    init?(_ data: Data) {
        let b = [UInt8](data)
        guard b.count >= 5, b[0] == 0x00 else { return nil }

        // 短帧：尾部 1 字节 CRC8（覆盖 bytes[2..n-2]）
        if SCPFrame.crc8(Array(b[2..<(b.count - 1)])) == b[b.count - 1] {
            bytes = b
            kind = .short
            return
        }

        // 长帧：第 3 字节是载荷长度，尾部 2 字节小端 CRC16
        if b.count >= 6, Int(b[3]) + 6 == b.count {
            let trailer = UInt16(b[b.count - 2]) | (UInt16(b[b.count - 1]) << 8)
            if SCPFrame.crc16(Array(b[2..<(b.count - 2)])) == trailer {
                bytes = b
                kind = .application
                return
            }
        }
        return nil
    }

    var address: UInt8 { bytes[1] }
    var command: UInt8 { bytes[2] }
    /// 短帧里是类型；长帧里这个字节是长度，没有类型含义。
    var type: UInt8? { kind == .application ? nil : bytes[3] }
    var payload: [UInt8] {
        kind == .application
            ? Array(bytes[4..<(bytes.count - 2)])
            : Array(bytes[4..<(bytes.count - 1)])
    }

    /// 命令基码：清掉 bit7（响应标志）和 bit5（新固件偏移）。
    /// 0xA6→0x06、0xB0→0x10、0xA8→0x08、0xE6→0x46，新旧固件因此共用一个判据。
    var base: UInt8 { bytes[2] & 0x5F }

    var hex: String { bytes.map { String(format: "%02X", Int($0)) }.joined(separator: " ") }

    var summary: String {
        if kind == .application {
            return String(
                format: "应用帧 cmd 0x%02X base 0x%02X 载荷 %d",
                Int(command), Int(base), payload.count
            )
        }
        return String(
            format: "cmd 0x%02X base 0x%02X type 0x%02X 载荷 %d",
            Int(command), Int(base), Int(bytes[3]), payload.count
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

    /// 长帧（应用帧）的 CRC16：poly 0x755B、初值 0、不反射、小端存放。
    static func crc16(_ data: [UInt8]) -> UInt16 {
        var crc: UInt32 = 0
        for byte in data {
            crc ^= UInt32(byte) << 8
            for _ in 0..<8 {
                crc = (crc & 0x8000) != 0 ? ((crc << 1) ^ 0x755B) & 0xFFFF : (crc << 1) & 0xFFFF
            }
        }
        return UInt16(crc)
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

/// 请求 → 期望响应。
/// 读类命令的响应码与请求码不同（读亮度 0x02 → 响应 0x86 / 0xA6），
/// 写类命令的响应码 = 请求码 | 0xA0（基码不变，如 0x46→0xE6）。
struct ResponseKey {
    /// 可接受的响应基码（部分功能的响应地址/命令会随固件变化，允许多个候选）。
    let bases: [UInt8]
    /// 期望类型；nil = 该功能的类型字节不稳定，只看基码。
    let type: UInt8?
    /// 宽松模式：命令号/字段还不确定时，不按基码过滤，把窗口内最后一帧交上去。
    /// 请求通道是串行的，同一时刻只有一条命令在飞，所以不会串台。
    var permissive: Bool = false

    /// 未知命令用：有帧就收，等 250ms 稳定后取最后一帧。
    static let any = ResponseKey(bases: [], type: nil, permissive: true)

    func matches(_ frame: SCPFrame) -> Bool {
        if permissive { return true }
        guard bases.contains(frame.base) else { return false }
        guard let type, let frameType = frame.type else { return true }
        return frameType == type
    }

    var label: String {
        let basesText = bases.map { String(format: "0x%02X", Int($0)) }.joined(separator: "/")
        guard let type else { return "base \(basesText)（不校验类型）" }
        return String(format: "base %@ type 0x%02X", basesText, Int(type))
    }

    static func forCommand(_ command: [UInt8]) -> ResponseKey? {
        guard command.count >= 4 else { return nil }
        let address = command[1]
        let cmd = command[2]
        let type = command[3]

        switch (cmd, type) {
        case (0x02, 0x23): return ResponseKey(bases: [0x06], type: 0x23)      // 读亮度
        case (0x10, 0x02):
            // 0xC9 = 遥测（长帧，类型字节是长度、不能用），0xC0 = 使用天数
            return address == 0xC9
                ? ResponseKey(bases: [0x10], type: nil)
                : ResponseKey(bases: [0x00, 0x10], type: nil)
        case (0x00, 0x00): return ResponseKey(bases: [0x08], type: 0x00)      // 固件版本
        case (0x00, 0x03): return ResponseKey(bases: [0x08], type: 0x03)      // 产品号
        // 电池电压：旧固件回 0x88，你这台回 0x84（实测 00 C0 84 21 E1 05 00 00 FC）
        case (0x00, 0x21): return ResponseKey(bases: [0x08, 0x04], type: 0x21)
        case (0x00, 0x23): return ResponseKey(bases: [0x04], type: 0x23)      // 振动设置
        case (0x00, 0x25): return ResponseKey(bases: [0x04], type: 0x25)      // FlexBattery
        case (0x05, 0x22): return ResponseKey(bases: [0x05], type: 0x22)      // FlexPuff
        case (0x07, 0x24): return ResponseKey(bases: [0x07], type: 0x24)      // 暂停模式 / 自动启动
        // 记录读取 cmd 0x00D：响应基码会随载荷长度变（E=1→0x8D，E=2→0x89，E=3→0x8B），
        // 基码掩码 0x5F 恰好把 E 位也掩进去了，所以这里只做宽松匹配。
        case (0x05, 0x03): return ResponseKey(bases: [], type: nil, permissive: true)
        default:
            // 写类命令只回 ACK：0x44→0xE4、0x45→0xE5、0x46→0xE6、0x47→0xE7
            return ResponseKey(bases: [cmd & 0x5F], type: type)
        }
    }
}

// MARK: - 载荷速览（字段未定时用）

/// 官方固件给的载荷结构还没对齐（同一字段在不同固件上会漂移），
/// 所以这两条读只做「如实呈现」：原始字节 + 16 位小端字列表，
/// 由读数对照官方 App 的数字来定字段偏移，不在这里编数值。
enum PayloadScan {
    static func hex(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02X", Int($0)) }.joined(separator: " ")
    }

    static func words(_ bytes: [UInt8], limit: Int = 10) -> String {
        var out: [String] = []
        var i = 0
        while i + 1 < bytes.count && out.count < limit {
            out.append(String(UInt16(bytes[i]) | (UInt16(bytes[i + 1]) << 8)))
            i += 2
        }
        return out.joined(separator: " / ")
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
            case 0x08, 0x04:
                // 电池电压：本机回 0x84 0x21（实测 00 C0 84 21 E1 05 00 00 FC）
                parseHolderFrame(frame, into: &result)
            default:
                // 基码本身也可能随固件漂移：带 01 01 标记的长帧一律按遥测解析
                if p.count >= 8, findPair(p, 0x01, 0x01) != nil {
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
    /// 也包含 ILUMA One 对 holder 版命令（param=1）的拒绝：`02 00 00 00`。
    /// 看到它就是「这条命令不支持」，应当换下一条候选，而不是当成应答成功。
    static func isStatusAck(_ p: [UInt8]) -> Bool {
        guard (4...5).contains(p.count), p[0] == 0x02 else { return false }
        return p.dropFirst().allSatisfy { $0 == 0x00 }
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
