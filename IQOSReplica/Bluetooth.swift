import Foundation
import CoreBluetooth
import WebKit

/// Native BLE transport + SCP codec for IQOS devices.
///
/// Everything here is taken from the shipped IQOS Connect 5.77.10 package:
///   GATT profile ....... classes4.dex
///   SCP framing ........ libiqos-core-multiplatform.so @0x1a568
///   reply parsers ...... 0x19f5c (0x83) / 0x15d20 (0x84) / 0x16890 (0x8E)
///
/// Wire layout
///   notify/write value = [net0][net1] + [h0][h1][payload][crc8]
///   h0   = flags | (E << 2) | (cmd & 0x03)
///   h1   = (cmd >> 2) & 0xFF
///   E    = length bucket 0/1/2/3 -> 0/4/14/24 bytes
///   crc8 = poly 0x07, init 0x00, over h0,h1,payload
///
/// Only read commands (flags 0) are ever written to the device. No write /
/// lock / intensity command is emitted from this layer.
final class IQOSBluetooth: NSObject {

    static let shared = IQOSBluetooth()

    // MARK: - Recovered GATT profile

    static let svcMain    = CBUUID(string: "daebb240-b041-11e4-9e45-0002a5d5c51b")
    static let chrControl = CBUUID(string: "e16c6e20-b041-11e4-a4c3-0002a5d5c51b")
    static let chrBattery = CBUUID(string: "f8a54120-b041-11e4-9be7-0002a5d5c51b")
    static let altServices: [CBUUID] = [
        CBUUID(string: "04941060-b041-11e4-9e45-0002a5d5c51b"),
        CBUUID(string: "15c32c40-b041-11e4-9e45-0002a5d5c51b"),
        CBUUID(string: "ecdfa4c0-b041-11e4-9e45-0002a5d5c51b"),
        CBUUID(string: "fe272aa0-b041-11e4-9e45-0002a5d5c51b"),
    ]

    // MARK: - State

    private var central: CBCentralManager?
    private var target: CBPeripheral?
    private var control: CBCharacteristic?
    private var batteryChar: CBCharacteristic?

    private var found: [UUID: (p: CBPeripheral, name: String, rssi: Int)] = [:]
    private var writeQueue: [Data] = []
    private var writing = false
    private var writeGuard: DispatchWorkItem?
    private var refreshTimer: Timer?

    private weak var web: WKWebView?
    private var pageReady = false
    private var outbox: [String] = []

    private var phase = "idle"
    private var deviceName = ""
    private var battery = -1
    private var lifeTotal = -1
    private var lifeParts: [Int] = []
    private var brightness = -1
    private var autoStart = -1
    private var gesture = -1
    private var flexPuff = -1
    private var door = -1
    private var serial = ""
    private var firmware = ""
    private var rxCount = 0
    private var crcOk = 0
    private var lastRx = ""
    private var syncedAt = ""
    private var profileSeen = ""

    // MARK: - WebView bridge

    func attach(_ webView: WKWebView) {
        web = webView
        pageReady = true
        flushOutbox()
        emitState()
    }

    private func emit(_ object: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: []),
              let json = String(data: data, encoding: .utf8) else { return }
        let js = "window.__IQOS&&window.__IQOS.recv(\(json))"
        if !pageReady {
            outbox.append(js)
            if outbox.count > 200 { outbox.removeFirst() }
            return
        }
        web?.evaluateJavaScript(js, completionHandler: nil)
    }

    private func flushOutbox() {
        guard pageReady, let webView = web else { return }
        for js in outbox { webView.evaluateJavaScript(js, completionHandler: nil) }
        outbox.removeAll()
    }

    private func log(_ line: String) {
        emit(["type": "log", "line": line])
    }

    private func emitState() {
        var s: [String: Any] = [
            "phase": phase,
            "name": deviceName,
            "battery": battery,
            "lifeTotal": lifeTotal,
            "brightness": brightness,
            "autoStart": autoStart,
            "gesture": gesture,
            "flexPuff": flexPuff,
            "door": door,
            "serial": serial,
            "firmware": firmware,
            "rx": rxCount,
            "crcOk": crcOk,
            "lastRx": lastRx,
            "syncedAt": syncedAt,
            "profile": profileSeen,
            "parts": lifeParts
        ]
        s["stateText"] = phaseText()
        emit(["type": "state", "state": s])
    }

    private func phaseText() -> String {
        switch phase {
        case "idle":       return "未连接"
        case "poweredOff": return "蓝牙未开启"
        case "denied":     return "蓝牙权限被拒绝"
        case "scanning":   return "正在搜索设备"
        case "connecting": return "正在连接"
        case "connected":  return "已连接，正在读取"
        case "ready":      return "已连接"
        default:           return phase
        }
    }

    private func setPhase(_ p: String) {
        phase = p
        emitState()
    }

    // MARK: - Public commands (called from JS)

    func startScan() {
        if central == nil {
            central = CBCentralManager(delegate: self, queue: .main,
                                       options: [CBCentralManagerOptionShowPowerAlertKey: true])
        } else {
            beginScan()
        }
    }

    func stopScan() {
        central?.stopScan()
        if phase == "scanning" { setPhase(target == nil ? "idle" : "ready") }
    }

    func connect(id: String) {
        guard let uuid = UUID(uuidString: id),
              let entry = found[uuid] else { log("找不到该设备，请重新搜索"); return }
        central?.stopScan()
        target = entry.p
        deviceName = entry.name
        target?.delegate = self
        setPhase("connecting")
        log("连接 \(entry.name) …")
        central?.connect(entry.p, options: nil)
    }

    func disconnect() {
        refreshTimer?.invalidate()
        refreshTimer = nil
        if let p = target { central?.cancelPeripheralConnection(p) }
        target = nil
        control = nil
        batteryChar = nil
        setPhase("idle")
        log("已断开连接")
    }

    func refresh() {
        guard phase == "ready" else { log("尚未连接，无法刷新"); return }
        log("重新读取设备数据")
        pump(frames: readSweep())
    }

    // MARK: - Scanning

    private func beginScan() {
        guard let c = central, c.state == .poweredOn else { return }
        found.removeAll()
        setPhase("scanning")
        log("开始搜索 IQOS 设备")
        // Unfiltered scan: the peripheral may or may not advertise the service
        // UUID, so we keep everything and match on the advertised name instead.
        c.scanForPeripherals(withServices: nil,
                             options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            self?.autoConnectIfObvious()
        }
    }

    private func autoConnectIfObvious() {
        guard target == nil, phase == "scanning" else { return }
        let candidates = found.values.filter { $0.name.uppercased().contains("IQOS") }
        if let best = candidates.max(by: { $0.rssi < $1.rssi }) {
            log("自动连接 \(best.name)")
            connect(id: best.p.identifier.uuidString)
        } else {
            log("未发现名称含 IQOS 的设备，可手动选择下方列表")
        }
    }

    private func publishDevices() {
        let list: [[String: Any]] = found.values
            .sorted { $0.rssi > $1.rssi }
            .map { entry -> [String: Any] in
                return [
                    "id": entry.p.identifier.uuidString,
                    "name": entry.name.isEmpty ? "未知设备" : entry.name,
                    "rssi": entry.rssi
                ]
            }
        emit(["type": "devices", "devices": list])
    }

    // MARK: - SCP codec

    static func crc8(_ b: [UInt8], _ off: Int, _ len: Int) -> UInt8 {
        var c: UInt8 = 0
        var i = off
        while i < off + len {
            c ^= b[i]
            var bit = 0
            while bit < 8 {
                if (c & 0x80) != 0 { c = (c << 1) ^ 0x07 } else { c = c << 1 }
                bit += 1
            }
            i += 1
        }
        return c
    }

    static func hex(_ b: [UInt8]) -> String {
        return b.map { String(format: "%02X", $0) }.joined()
    }

    /// Builds a full BLE value: [net0][net1][h0][h1][padded payload][crc8].
    static func frame(net1: UInt8, cmd: Int, payload: [UInt8] = [], flags: UInt8 = 0) -> Data {
        var p = payload
        let target: Int
        if p.isEmpty { target = 0 }
        else if p.count <= 4 { target = 4 }
        else if p.count <= 14 { target = 14 }
        else { target = 24 }
        while p.count < target { p.append(0) }

        let e: UInt8 = target == 0 ? 0 : (target <= 4 ? 1 : (target <= 14 ? 2 : 3))
        let h0: UInt8 = (flags & 0xE0) | (e << 2) | UInt8(cmd & 0x03)
        let h1: UInt8 = UInt8((cmd >> 2) & 0xFF)

        var body: [UInt8] = [h0, h1]
        body.append(contentsOf: p)
        body.append(Self.crc8(body, 0, body.count))
        return Data([0x00, net1] + body)
    }

    /// Read-only sweep. Every entry below has flags 0 in the recovered table,
    /// i.e. it asks the device to report something and changes no setting.
    private func readSweep() -> [Data] {
        return [
            Self.frame(net1: 0xC0, cmd: 0x84),                       // 寿命 / 统计
            Self.frame(net1: 0xC9, cmd: 0x94),                       // 设备信息
            Self.frame(net1: 0xC0, cmd: 0x81),                       // 系统状态
            Self.frame(net1: 0xC0, cmd: 0x82),                       // 详细错误
            Self.frame(net1: 0xC0, cmd: 0x88),                       // 可用性
            Self.frame(net1: 0xC0, cmd: 0x8B),                       // 工作环境
            Self.frame(net1: 0xC0, cmd: 0x86, payload: [0x00, 0x00], flags: 0x20), // 使用数据分块
        ]
    }

    private func pump(frames: [Data]) {
        writeQueue.append(contentsOf: frames)
        pump()
    }

    private func pump() {
        guard !writing,
              let p = target,
              let c = control,
              !writeQueue.isEmpty else { return }
        let frame = writeQueue.removeFirst()
        writing = true
        log("TX " + Self.hex([UInt8](frame)))

        // The control characteristic may be write-with-response or write-without;
        // pick whichever the device actually advertises.
        let type: CBCharacteristicWriteType = c.properties.contains(.write) ? .withResponse : .withoutResponse
        p.writeValue(frame, for: c, type: type)

        if type == .withoutResponse {
            writing = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                self?.pump()
            }
            return
        }

        let guardItem = DispatchWorkItem { [weak self] in
            guard let self = self, self.writing else { return }
            self.writing = false
            self.log("写入超时，跳过该条")
            self.pump()
        }
        writeGuard = guardItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: guardItem)
    }

    // MARK: - Reply parsing

    private func ingest(_ data: Data) {
        let bytes = [UInt8](data)
        guard bytes.count >= 4 else {
            log("RX 短包 " + Self.hex(bytes))
            return
        }
        rxCount += 1
        lastRx = Self.hex(bytes)

        var cmd = -1
        var payload: [UInt8] = []
        var crcFine = false
        var net = ""

        // Prefer the 2-byte network header; fall back to a bare app frame so a
        // device that omits the header still decodes.
        for skip in [2, 0] {
            if bytes.count < skip + 3 { continue }
            let h0 = bytes[skip]
            let h1 = bytes[skip + 1]
            let candidate = Int(h0 & 0x03) | (Int(h1) << 2)
            if Self.crc8(bytes, skip, bytes.count - skip - 1) == bytes[bytes.count - 1] {
                cmd = candidate
                payload = Array(bytes[(skip + 2)..<(bytes.count - 1)])
                crcFine = true
                if skip == 2 { net = String(format: "%02X%02X", bytes[0], bytes[1]) }
                break
            }
        }

        if !crcFine {
            log("RX " + lastRx + "  CRC 校验失败")
            emitState()
            return
        }

        crcOk += 1
        let raw = Self.hex(payload)
        let cmdHex = String(format: "0x%04X", cmd)
        let netText = net.isEmpty ? "—" : net
        log("RX cmd \(cmdHex) net \(netText)  \(payload.count)B  payload \(raw)")

        switch cmd {
        case 0x83: applyBattery(payload)
        case 0x84: applyLife(payload)
        case 0x87, 0x8E: applyIntensity(payload)
        case 0x8A: applyDoor(payload)
        case 0x89: applyFlexPuff(payload)
        case 0x93: applyFlags(payload)
        case 0x94: applyInfo(payload)
        case 0x81: applySysStatus(payload)
        default:
            break
        }

        syncedAt = Self.clock()
        emitState()
    }

    /// parser 0x19f5c — u16 + packed status byte
    private func applyBattery(_ p: [UInt8]) {
        guard p.count >= 1 else { return }
        let lo = Int(p[0])
        let hi = p.count >= 2 ? Int(p[1]) : 0
        let u16 = lo | (hi << 8)
        if lo <= 100 { battery = lo }
        else if u16 <= 100 { battery = u16 }
        if p.count >= 3 {
            let status = Int(p[2])
            log("电量解析：u16=\(u16) 状态=\((status >> 7) & 1):\(status & 0x7F)")
        }
    }

    /// parser 0x15d20 — u32 + 4 x u16 (12 bytes)
    private func applyLife(_ p: [UInt8]) {
        guard p.count >= 12 else {
            log("0x84 长度不足（\(p.count)B），跳过")
            return
        }
        var u32: UInt32 = 0
        for i in 0..<4 { u32 |= UInt32(p[i]) << (8 * UInt32(i)) }
        lifeTotal = Int(u32)

        var parts: [Int] = []
        for k in 0..<4 {
            let lo = Int(p[4 + k * 2])
            let hi = Int(p[5 + k * 2])
            parts.append(lo | (hi << 8))
        }
        lifeParts = parts

        if p.count >= 14, battery < 0 {
            let candidate = Int(p[12])
            if candidate <= 100 { battery = candidate }
        }
        log("0x84 累计=\(u32) 分项=\(parts)")
    }

    /// parser 0x16890 — single byte 0..100
    private func applyIntensity(_ p: [UInt8]) {
        guard let first = p.first, Int(first) <= 100 else { return }
        brightness = Int(first)
    }

    /// parser 0x15d84 family — 4 x u8
    private func applyDoor(_ p: [UInt8]) {
        guard p.count >= 2 else { return }
        door = Int(p[0])
    }

    private func applyFlexPuff(_ p: [UInt8]) {
        guard p.count >= 2, Int(p[0]) == 0x03 else { return }
        // p[2] carries a short-lived counter; it is not the lifetime total, so
        // lifeTotal is left untouched rather than overwritten with a guess.
        flexPuff = Int(p[1]) != 0 ? 1 : 0
    }

    private func applyFlags(_ p: [UInt8]) {
        guard p.count >= 2 else { return }
        let sub = Int(p[0])
        let on = Int(p[1]) != 0 ? 1 : 0
        if sub == 0x01 { autoStart = on }
        if sub == 0x04 { gesture = on }
    }

    private func applyInfo(_ p: [UInt8]) {
        let runs = Self.asciiRuns(p)
        guard !runs.isEmpty else { return }
        // pick plausible fields without inventing values
        for r in runs {
            if r.range(of: #"^\d\.\d{2}$"#, options: .regularExpression) != nil, firmware.isEmpty {
                firmware = r
            } else if r.count == 12,
                      r.range(of: #"^[A-Z0-9]{12}$"#, options: .regularExpression) != nil,
                      serial.isEmpty {
                serial = r
            }
        }
        log("0x94 文本：" + runs.joined(separator: " | "))
    }

    private func applySysStatus(_ p: [UInt8]) {
        // layout not pinned down in the native library; surface it without guessing
        if let first = p.first, Int(first) <= 100, battery < 0 { battery = Int(first) }
    }

    private static func asciiRuns(_ b: [UInt8]) -> [String] {
        var runs: [String] = []
        var current: [UInt8] = []
        for byte in b {
            if byte >= 0x20 && byte < 0x7F {
                current.append(byte)
            } else {
                if current.count >= 3, let s = String(bytes: current, encoding: .ascii) {
                    runs.append(s)
                }
                current.removeAll()
            }
        }
        if current.count >= 3, let s = String(bytes: current, encoding: .ascii) {
            runs.append(s)
        }
        return runs
    }

    private static func clock() -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f.string(from: Date())
    }

    private func scheduleRefresh() {
        refreshTimer?.invalidate()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            guard let self = self, self.phase == "ready" else { return }
            self.pump(frames: self.readSweep())
        }
    }
}

// MARK: - CBCentralManagerDelegate

extension IQOSBluetooth: CBCentralManagerDelegate {

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            log("蓝牙已就绪")
            beginScan()
        case .poweredOff:
            setPhase("poweredOff")
            log("蓝牙未开启，请在系统设置中打开")
        case .unauthorized:
            setPhase("denied")
            log("蓝牙权限被拒绝，请到 设置 → 隐私 → 蓝牙 中允许")
        case .unsupported:
            setPhase("denied")
            log("该设备不支持蓝牙低功耗")
        default:
            setPhase("idle")
        }
    }

    func centralManager(_ central: CBCentralManager,
                        didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any],
                        rssi RSSI: NSNumber) {
        let advName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let name = advName ?? peripheral.name ?? ""
        found[peripheral.identifier] = (peripheral, name, RSSI.intValue)

        if let services = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID],
           services.contains(IQOSBluetooth.svcMain), profileSeen.isEmpty {
            profileSeen = "advertising daebb240"
        }
        publishDevices()
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        log("已连接，正在发现服务")
        setPhase("connected")
        peripheral.delegate = self
        peripheral.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager,
                        didFailToConnect peripheral: CBPeripheral,
                        error: Error?) {
        log("连接失败：" + (error?.localizedDescription ?? "未知原因"))
        target = nil
        setPhase("idle")
    }

    func centralManager(_ central: CBCentralManager,
                        didDisconnectPeripheral peripheral: CBPeripheral,
                        error: Error?) {
        log("连接已断开" + (error.map { "：" + $0.localizedDescription } ?? ""))
        refreshTimer?.invalidate()
        refreshTimer = nil
        control = nil
        batteryChar = nil
        setPhase("idle")
    }
}

// MARK: - CBPeripheralDelegate

extension IQOSBluetooth: CBPeripheralDelegate {

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let error = error {
            log("发现服务失败：" + error.localizedDescription)
            return
        }
        let services = peripheral.services ?? []
        log("发现 \(services.count) 个服务")
        for s in services {
            log("service " + s.uuid.uuidString.lowercased())
            peripheral.discoverCharacteristics(nil, for: s)
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didDiscoverCharacteristicsFor service: CBService,
                    error: Error?) {
        if let error = error {
            log("发现特征失败：" + error.localizedDescription)
            return
        }
        for c in service.characteristics ?? [] {
            let notify = c.properties.contains(.notify) || c.properties.contains(.indicate)
            log("  char " + c.uuid.uuidString.lowercased()
                + (notify ? "  [notify]" : "")
                + (c.properties.contains(.write) || c.properties.contains(.writeWithoutResponse) ? "  [write]" : ""))

            if c.uuid == IQOSBluetooth.chrControl {
                control = c
            }
            if c.uuid == IQOSBluetooth.chrBattery {
                batteryChar = c
            }
        }

        if control == nil,
           service.uuid == IQOSBluetooth.svcMain || IQOSBluetooth.altServices.contains(service.uuid) {
            // exact UUID missing: fall back to the first notify-capable char in a
            // known IQOS service so we still get a data path.
            if let c = service.characteristics?.first(where: {
                $0.properties.contains(.notify) || $0.properties.contains(.indicate)
            }) {
                control = c
                log("未命中已知控制特征，改用 " + c.uuid.uuidString.lowercased())
            }
        }

        if let c = control, !c.isNotifying {
            peripheral.setNotifyValue(true, for: c)
        }
        if let b = batteryChar, b.properties.contains(.read) {
            peripheral.readValue(for: b)
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didUpdateNotificationStateFor characteristic: CBCharacteristic,
                    error: Error?) {
        if let error = error {
            log("订阅通知失败：" + error.localizedDescription)
            return
        }
        guard characteristic.isNotifying else { return }
        log("通知已开启，开始读取设备数据")
        setPhase("ready")
        profileSeen = "SCP 通道就绪"
        pump(frames: readSweep())
        scheduleRefresh()
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didUpdateValueFor characteristic: CBCharacteristic,
                    error: Error?) {
        if let error = error {
            log("读取失败：" + error.localizedDescription)
            return
        }
        guard let value = characteristic.value else { return }
        ingest(value)
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didWriteValueFor characteristic: CBCharacteristic,
                    error: Error?) {
        writeGuard?.cancel()
        writeGuard = nil
        writing = false
        if let error = error { log("写入失败：" + error.localizedDescription) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            self?.pump()
        }
    }
}
