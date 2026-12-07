import Foundation
import CoreBluetooth
import Combine

@MainActor
final class BLEManager: NSObject, ObservableObject {

    // MARK: - Published state

    @Published private(set) var centralState: CBManagerState = .unknown
    @Published private(set) var isScanning = false
    @Published private(set) var discovered: [CBPeripheral] = []
    @Published private(set) var connectedPeripheral: CBPeripheral?
    @Published private(set) var deviceModel: DeviceModel = .unknown
    @Published private(set) var deviceInfo: DeviceInfo = DeviceInfo()
    @Published private(set) var batteryPercent: Int?
    @Published private(set) var rssi: Int = 0
    @Published var log: [LogEntry] = []
    @Published var lastError: String?
    @Published var scpReady = false          // SCP 特征值订阅完成，可以发命令了
    @Published private(set) var connectingName: String?
    @Published private(set) var connectionPhase: String = ""

    struct DeviceInfo {
        var modelNumber: String?
        var serialNumber: String?
        var softwareRevision: String?
        var manufacturer: String?
    }

    struct LogEntry: Identifiable {
        let id = UUID()
        let time = Date()
        let direction: Direction
        let bytes: String
        let note: String
        enum Direction { case tx, rx, info, error }
    }

    // MARK: - Internals

    private var central: CBCentralManager!
    private var scpCharacteristic: CBCharacteristic?
    private var batteryCharacteristic: CBCharacteristic?
    private var peripheralDelegate: BLEPeripheralDelegate?
    private var responseContinuation: CheckedContinuation<Data, Error>?
    private var responseTimeoutTask: Task<Void, Never>?
    // 串行命令通道：awaitingResponse 表示通道被占用；后来的 request 排队而不是报 busy。
    private var awaitingResponse = false
    private var slotWaiters: [CheckedContinuation<Void, Error>] = []
    private var collectedFrames: [Data] = []
    private var connectTimeoutTask: Task<Void, Never>?
    private var pendingPeripheral: CBPeripheral?
    private var advertisedNames: [UUID: String] = [:]

    nonisolated override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    // MARK: - Scan / connect

    func startScan() {
        guard central.state == .poweredOn else {
            lastError = "蓝牙未开启或权限未授权（当前状态：\(central.state.rawValue)）"
            return
        }
        discovered.removeAll()
        isScanning = true
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        addLog(.info, bytes: "", note: "开始扫描 IQOS 设备")
    }

    func stopScan() {
        central.stopScan()
        isScanning = false
    }

    func connect(_ peripheral: CBPeripheral) {
        stopScan()
        let delegate = BLEPeripheralDelegate(owner: self)
        peripheralDelegate = delegate
        lastError = nil

        // iOS 可能已在系统层面连着这台设备（配对记录/官方 App 残留）。
        // 此时再调 connect 会一直挂起，直接接管已连接实例。
        let systemConnected = central.retrieveConnectedPeripherals(withServices: [GATT.coreService])
        if let existing = systemConnected.first(where: { $0.identifier == peripheral.identifier }) {
            existing.delegate = delegate
            addLog(.info, bytes: "", note: "设备已被系统连接，直接接管")
            connectingName = existing.name ?? peripheral.name ?? "未知设备"
            handleConnected(existing)
            return
        }

        pendingPeripheral = peripheral
        connectingName = peripheral.name ?? "未知设备"
        connectionPhase = "发起连接"
        peripheral.delegate = delegate
        central.connect(peripheral, options: nil)
        addLog(.info, bytes: "", note: "正在连接 \(peripheral.name ?? "未知设备")")

        connectTimeoutTask?.cancel()
        connectTimeoutTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 20_000_000_000)
            guard let self else { return }
            await self.onConnectTimeout()
        }
    }

    private func onConnectTimeout() {
        guard connectedPeripheral == nil, let p = pendingPeripheral else { return }
        central.cancelPeripheralConnection(p)
        pendingPeripheral = nil
        connectingName = nil
        connectionPhase = ""
        handleFailure("连接超时：20 秒内 iOS 未收到设备应答（错误码 6/7 表示链路层连接失败）。请：1) 长按 IQOS 按键 10 秒重启；2) iOS 设置→蓝牙→忽略此设备后开关一次蓝牙；3) 确保官方 App 未占用设备。")
    }

    private func bleErrorDetail(_ error: Error?) -> String {
        guard let error else { return "无返回错误" }
        let ns = error as NSError
        return "\(ns.domain) 码 \(ns.code)：\(ns.localizedDescription)"
    }

    private func clearConnectState() {
        connectTimeoutTask?.cancel()
        connectTimeoutTask = nil
        pendingPeripheral = nil
        connectingName = nil
        connectionPhase = ""
    }

    func disconnect() {
        responseContinuation?.resume(throwing: BLEError.disconnected)
        responseContinuation = nil
        for waiter in slotWaiters { waiter.resume(throwing: BLEError.disconnected) }
        slotWaiters = []
        awaitingResponse = false
        responseTimeoutTask?.cancel()
        responseTimeoutTask = nil
        if let p = connectedPeripheral { central.cancelPeripheralConnection(p) }
        clearConnectState()
        connectedPeripheral = nil
        scpCharacteristic = nil
        batteryCharacteristic = nil
        batteryPercent = nil
        deviceModel = .unknown
        deviceInfo = DeviceInfo()
        scpReady = false
    }

    // MARK: - IO primitives

    /// 取得串行命令通道。忙时不报错，排队等待，避免 TabView 切换导致的并发刷新全部失败。
    private func acquireSlot() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            if awaitingResponse {
                slotWaiters.append(continuation)
            } else {
                awaitingResponse = true
                continuation.resume()
            }
        }
    }

    private func releaseSlot() {
        if !slotWaiters.isEmpty {
            let next = slotWaiters.removeFirst()
            next.resume() // 通道继续占用，交给下一个等待者
        } else {
            awaitingResponse = false
        }
    }

    /// Write a command and wait for the next SCP notification frame.
    func request(_ command: [UInt8], note: String = "") async throws -> Data {
        guard let peripheral = connectedPeripheral, let scp = scpCharacteristic else {
            throw BLEError.notConnected
        }
        try await acquireSlot()
        defer { releaseSlot() }

        let data = Data(command)
        addLog(.tx, bytes: data.hexString, note: note)

        return try await withCheckedThrowingContinuation { continuation in
            responseContinuation = continuation
            collectedFrames = []

            responseTimeoutTask?.cancel()
            responseTimeoutTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 1_500_000_000) // 1.5s（设备实测 75ms 应答）
                guard let self else { return }
                await self.timeoutResponse()
            }

            peripheral.writeValue(data, for: scp, type: .withResponse)
        }
    }

    /// Write a command without waiting for a response frame.
    func send(_ command: [UInt8], note: String = "") async throws {
        guard let peripheral = connectedPeripheral, let scp = scpCharacteristic else {
            throw BLEError.notConnected
        }
        let data = Data(command)
        addLog(.tx, bytes: data.hexString, note: note)
        peripheral.writeValue(data, for: scp, type: .withResponse)
        try await Task.sleep(nanoseconds: 80_000_000) // 80ms spacing between commands
    }

    func sendSequence(_ commands: [[UInt8]], note: String) async throws {
        for (index, command) in commands.enumerated() {
            try await send(command, note: "\(note) \(index + 1)/\(commands.count)")
        }
    }

    func readBattery() async throws -> Int? {
        guard let peripheral = connectedPeripheral, let characteristic = batteryCharacteristic else {
            return nil
        }
        // CoreBluetooth local read requires the characteristic to be readable;
        // if it is notify-only, wait for the next notification instead.
        if characteristic.properties.contains(.read) {
            peripheral.readValue(for: characteristic)
            return nil
        }
        return nil
    }

    // MARK: - Callback entry points (called from BLEPeripheralDelegate)

    func handleConnected(_ peripheral: CBPeripheral) {
        clearConnectState()
        connectedPeripheral = peripheral
        connectionPhase = "发现服务"
        addLog(.info, bytes: "", note: "连接成功，开始发现服务")
        peripheral.discoverServices(nil)
    }

    func handleServices(_ services: [CBService]) {
        let found = services.map { $0.uuid.uuidString }.joined(separator: ", ")
        connectionPhase = "发现服务（\(services.count) 个）"
        addLog(.info, bytes: "", note: "服务列表: \(found)")
        var matched = false
        for service in services {
            if service.uuid == GATT.coreService || service.uuid == GATT.deviceInfoService {
                matched = true
                connectedPeripheral?.discoverCharacteristics(nil, for: service)
            }
        }
        if !matched {
            connectionPhase = ""
            handleFailure("未发现 IQOS 服务。请确认设备型号受支持（ILUMA 系列）")
        }
    }

    func handleCharacteristics(_ characteristics: [CBCharacteristic], for service: CBService) {
        let found = characteristics.map { $0.uuid.uuidString }.joined(separator: ", ")
        addLog(.info, bytes: "", note: "特征值 [\(service.uuid.uuidString)]: \(found)")
        if service.uuid == GATT.coreService {
            for c in characteristics {
                if c.uuid == GATT.scpControlCharacteristic {
                    scpCharacteristic = c
                    connectionPhase = "订阅控制特征"
                    connectedPeripheral?.setNotifyValue(true, for: c)
                } else if c.uuid == GATT.batteryCharacteristic {
                    batteryCharacteristic = c
                    connectedPeripheral?.setNotifyValue(true, for: c)
                    if c.properties.contains(.read) {
                        connectedPeripheral?.readValue(for: c)
                    }
                }
            }
        } else if service.uuid == GATT.deviceInfoService {
            for c in characteristics {
                if c.properties.contains(.read) {
                    connectedPeripheral?.readValue(for: c)
                }
            }
        }
    }

    func handleValue(_ data: Data, from characteristic: CBCharacteristic) {
        addLog(.rx, bytes: data.hexString, note: characteristic.uuid.uuidString)

        if characteristic.uuid == GATT.batteryCharacteristic, data.count >= 3 {
            batteryPercent = Int(data[2])
            return
        }

        // Device info characteristics identified by short UUID prefix
        let uuidString = characteristic.uuid.uuidString.uppercased()
        if let text = String(data: data, encoding: .utf8) {
            if uuidString.hasPrefix("2A24") { deviceInfo.modelNumber = text }
            else if uuidString.hasPrefix("2A25") { deviceInfo.serialNumber = text }
            else if uuidString.hasPrefix("2A28") { deviceInfo.softwareRevision = text }
            else if uuidString.hasPrefix("2A29") { deviceInfo.manufacturer = text }
        }

        if characteristic.uuid == GATT.scpControlCharacteristic {
            // 真机固件（IQOS 4.1M / v145.6.0）的响应帧头与旧版 Rust 常量不同：
            // 实际观测到 [0x90,0x0A] / [0xB0,0x04]，而非 [0x90,0x22] / [0x80,0x02]。
            // 因此不再按帧头过滤：设备对每个请求只回一帧（实测 ~75ms），
            // 收到第一帧即视为响应，交由解析器按结构宽松识别。
            guard let continuation = responseContinuation else {
                addLog(.rx, bytes: data.hexString, note: "未请求的 SCP 通知（已忽略）")
                return
            }
            responseContinuation = nil
            collectedFrames.append(data)
            responseTimeoutTask?.cancel()
            responseTimeoutTask = nil
            addLog(.rx, bytes: data.hexString, note: "响应帧")
            continuation.resume(returning: data)
        }
    }

    func handleRSSI(_ value: NSNumber) {
        rssi = value.intValue
    }

    func handleFailure(_ message: String) {
        lastError = message
        addLog(.error, bytes: "", note: message)
    }

    private func timeoutResponse() {
        guard let continuation = responseContinuation else { return }
        responseContinuation = nil
        addLog(.error, bytes: "", note: "等待响应超时（1.5s 内未收到 SCP 通知）")
        continuation.resume(throwing: BLEError.timeout)
    }

    func addLog(_ direction: LogEntry.Direction, bytes: String, note: String) {
        let entry = LogEntry(direction: direction, bytes: bytes, note: note)
        log.append(entry)
        if log.count > 400 { log.removeFirst(log.count - 400) }
    }

    func clearLog() { log.removeAll() }
}

// MARK: - Errors

enum BLEError: LocalizedError {
    case notConnected
    case busy
    case timeout
    case disconnected
    case unsupported
    var errorDescription: String? {
        switch self {
        case .notConnected: return "设备未连接"
        case .busy: return "上一条命令尚未完成"
        case .timeout: return "等待设备响应超时"
        case .disconnected: return "设备已断开"
        case .unsupported: return "当前机型不支持该功能"
        }
    }
}

// MARK: - CBCentralManagerDelegate

extension BLEManager: CBCentralManagerDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        Task { @MainActor in
            self.centralState = central.state
            if central.state == .poweredOn {
                // 蓝牙就绪时自动开始扫描（onAppear 时状态通常还是 .unknown）
                if !self.isScanning && self.connectedPeripheral == nil && self.discovered.isEmpty {
                    self.startScan()
                }
            } else {
                self.isScanning = false
            }
        }
    }

    nonisolated func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let advName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let name = advName ?? peripheral.name
        guard let name, name.uppercased().contains("IQOS") else { return }
        Task { @MainActor in
            self.advertisedNames[peripheral.identifier] = name
            if !self.discovered.contains(where: { $0.identifier == peripheral.identifier }) {
                self.discovered.append(peripheral)
            }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        Task { @MainActor in
            // 优先用扫描时的广播名：iOS 连接后 peripheral.name 可能变成简名
            let name = self.advertisedNames[peripheral.identifier] ?? peripheral.name
            self.deviceModel = DeviceModel.from(localName: name)
            self.addLog(.info, bytes: "", note: "识别名称: \(name ?? "无") → \(self.deviceModel.rawValue)")
            self.handleConnected(peripheral)
            self.addLog(.info, bytes: "", note: "已连接，机型: \(self.deviceModel.rawValue)")
            peripheral.readRSSI()
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        Task { @MainActor in
            self.clearConnectState()
            let detail = self.bleErrorDetail(error)
            self.addLog(.error, bytes: "", note: "连接失败 \(detail)")
            self.handleFailure("连接失败：\(detail)。请重启 IQOS（长按按键 10 秒）并在 iOS 蓝牙设置里忽略此设备后重试。")
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        Task { @MainActor in
            let wasPending = self.pendingPeripheral?.identifier == peripheral.identifier
            self.clearConnectState()
            self.connectedPeripheral = nil
            self.scpCharacteristic = nil
            self.batteryCharacteristic = nil
            self.batteryPercent = nil
            let detail = self.bleErrorDetail(error)
            self.addLog(.info, bytes: "", note: "设备已断开 \(detail)")
            if wasPending {
                self.handleFailure("设备在连接阶段断开：\(detail)。请重启设备并清除 iOS 蓝牙配对记录后重试。")
            } else if let error {
                self.lastError = detail
            }
        }
    }
}

// MARK: - CBPeripheralDelegate bridge

final class BLEPeripheralDelegate: NSObject, CBPeripheralDelegate {
    private weak var owner: BLEManager?
    init(owner: BLEManager) { self.owner = owner }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        Task { @MainActor in
            if let error { self.owner?.handleFailure("发现服务失败: \(error.localizedDescription)"); return }
            self.owner?.handleServices(peripheral.services ?? [])
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        Task { @MainActor in
            if let error { self.owner?.handleFailure("发现特征值失败: \(error.localizedDescription)"); return }
            self.owner?.handleCharacteristics(service.characteristics ?? [], for: service)
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        Task { @MainActor in
            if let error { self.owner?.handleFailure("读取特征值失败: \(error.localizedDescription)"); return }
            guard let value = characteristic.value else { return }
            self.owner?.handleValue(value, from: characteristic)
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        Task { @MainActor in
            if let error {
                self.owner?.handleFailure("订阅通知失败: \(error.localizedDescription)")
                return
            }
            if characteristic.uuid == GATT.scpControlCharacteristic && characteristic.isNotifying {
                self.owner?.scpReady = true
                self.owner?.addLog(.info, bytes: "", note: "SCP 控制特征订阅成功，可开始读取")
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didReadRSSI RSSI: NSNumber, error: Error?) {
        Task { @MainActor in self.owner?.handleRSSI(RSSI) }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        if let error {
            Task { @MainActor in
                self.owner?.handleFailure("写入失败: \(error.localizedDescription)")
            }
        }
    }
}
