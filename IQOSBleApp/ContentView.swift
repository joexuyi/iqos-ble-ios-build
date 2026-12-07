import SwiftUI

@MainActor
struct ContentView: View {
    @StateObject private var ble = BLEManager()
    @State private var selectedTab = 0
    @State private var showError = false

    var body: some View {
        NavigationStack {
            Group {
                if ble.connectedPeripheral == nil {
                    ScanView(ble: ble)
                } else {
                    ConnectedView(ble: ble, selectedTab: $selectedTab)
                }
            }
            .navigationTitle("IQOS BLE")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    if ble.connectedPeripheral != nil {
                        Button("断开") { ble.disconnect() }
                    }
                }
            }
            .alert("错误", isPresented: $showError) {
                Button("确定", role: .cancel) { ble.lastError = nil }
            } message: {
                Text(ble.lastError ?? "")
            }
            .onChange(of: ble.lastError) { newValue in
                showError = newValue != nil
            }
        }
    }
}

// MARK: - Scan view

@MainActor
struct ScanView: View {
    @ObservedObject var ble: BLEManager

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.system(size: 56))
                .foregroundStyle(.tint)

            Text(ble.centralState == .poweredOn ? "扫描 IQOS 设备" : "蓝牙状态: \(ble.centralState.rawValue)")
                .font(.title2.bold())

            if ble.centralState != .poweredOn {
                Text("请在设置中开启蓝牙，并确认已允许本 App 使用蓝牙权限（设置 → 隐私与安全性 → 蓝牙）")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            } else {
                // 连接进度提示：点击设备后立刻可见
                if let name = ble.connectingName {
                    VStack(spacing: 8) {
                        ProgressView()
                        Text("正在连接 \(name)")
                            .font(.subheadline.bold())
                        Text(ble.connectionPhase)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                    .padding(.horizontal)
                } else {
                    if ble.isScanning {
                        ProgressView().scaleEffect(1.1)
                        Text("正在搜索附近设备…")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                if ble.discovered.isEmpty && ble.isScanning {
                    Text("请按住 IQOS 设备按键使其进入配对模式")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }

                if !ble.discovered.isEmpty {
                    List(ble.discovered, id: \.identifier) { peripheral in
                        Button {
                            ble.connect(peripheral)
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(peripheral.name ?? "未知设备")
                                        .font(.headline)
                                    Text(peripheral.identifier.uuidString)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .foregroundStyle(.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(ble.connectingName != nil)
                    }
                    .listStyle(.insetGrouped)
                    .frame(maxHeight: 260)
                }

                // 实时诊断日志，方便定位卡在哪一步
                if !ble.log.isEmpty {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(ble.log.suffix(8)) { entry in
                                Text(entry.bytes.isEmpty ? entry.note : "\(entry.note) \(entry.bytes)")
                                    .font(.system(.caption2, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    .frame(maxHeight: 120)
                    .padding(8)
                    .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                    .padding(.horizontal)
                }

                Button {
                    if ble.isScanning { ble.stopScan() } else { ble.startScan() }
                } label: {
                    Text(ble.isScanning ? "停止扫描" : "重新扫描")
                        .frame(maxWidth: 220)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }

            Spacer(minLength: 0)
        }
        .onAppear { if ble.centralState == .poweredOn && !ble.isScanning { ble.startScan() } }
    }
}

// MARK: - Connected view

@MainActor
struct ConnectedView: View {
    @ObservedObject var ble: BLEManager
    @Binding var selectedTab: Int

    var body: some View {
        VStack(spacing: 0) {
            StatusHeader(ble: ble)
            TabView(selection: $selectedTab) {
                ControlTab(ble: ble).tabItem { Label("控制", systemImage: "hand.raised") }.tag(0)
                DataTab(ble: ble).tabItem { Label("数据", systemImage: "chart.bar") }.tag(1)
                DebugTab(ble: ble).tabItem { Label("调试", systemImage: "terminal") }.tag(2)
            }
        }
        .onAppear { ble.addLog(.info, bytes: "", note: "进入设备页面") }
    }
}

@MainActor
struct StatusHeader: View {
    @ObservedObject var ble: BLEManager

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Label(ble.connectedPeripheral?.name ?? "IQOS", systemImage: "dot.radiowaves.left.and.right")
                    .font(.headline)
                Spacer()
                Text("\(ble.rssi) dBm").font(.caption).foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                StatusCard(title: "状态", value: "已连接", color: .green)
                StatusCard(title: "机型", value: ble.deviceModel.rawValue, color: .blue)
                StatusCard(title: "电量", value: ble.batteryPercent.map { "\($0)%" } ?? "--", color: .orange)
            }
        }
        .padding()
        .background(.regularMaterial)
    }
}

struct StatusCard: View {
    let title: String
    let value: String
    let color: Color
    var body: some View {
        VStack(spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.subheadline.bold()).foregroundStyle(color).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
    }
}

// MARK: - Control tab

@MainActor
struct ControlTab: View {
    @ObservedObject var ble: BLEManager
    @State private var busy = false

    var body: some View {
        List {
            Section("查找设备") {
                Button {
                    run { try await ble.send(Cmd.vibrateStart, note: "震动寻机 开始") }
                } label: {
                    Label("震动寻机（开始）", systemImage: "waveform")
                }
                Button(role: .destructive) {
                    run { try await ble.send(Cmd.vibrateStop, note: "震动寻机 停止") }
                } label: {
                    Label("停止震动", systemImage: "stop.circle")
                }
            }

            Section("设备锁") {
                Button { run { try await ble.sendSequence(Cmd.lockSequence, note: "锁定设备") } } label: {
                    Label("锁定设备", systemImage: "lock")
                }
                Button { run { try await ble.sendSequence(Cmd.unlockSequence, note: "解锁设备") } } label: {
                    Label("解锁设备", systemImage: "lock.open")
                }
            }

            Section("指示灯亮度") {
                Button { run { try await ble.sendSequence(Cmd.setBrightnessHigh, note: "亮度高") } } label: {
                    Label("高亮度", systemImage: "sun.max")
                }
                Button { run { try await ble.sendSequence(Cmd.setBrightnessLow, note: "亮度低") } } label: {
                    Label("低亮度", systemImage: "moon")
                }
                Button {
                    run {
                        let frame = try await ble.request(Cmd.loadBrightness, note: "读取亮度")
                        let level = try SimpleParser.brightness(frame)
                        let text = level.map { $0 ? "高" : "低" } ?? "未知（设备只回状态码）"
                        ble.addLog(.info, bytes: frame.hexString, note: "亮度: \(text)")
                    }
                } label: {
                    Label("读取亮度", systemImage: "arrow.down.circle")
                }
            }

            if ble.deviceModel.supportsAutoStart || ble.deviceModel.supportsSmartGesture {
                Section("手势与启动") {
                    if ble.deviceModel.supportsSmartGesture {
                        Button { run { try await ble.send(Cmd.smartGestureEnable, note: "智能手势 开") } } label: {
                            Label("智能手势 开启", systemImage: "hand.tap")
                        }
                        Button { run { try await ble.send(Cmd.smartGestureDisable, note: "智能手势 关") } } label: {
                            Label("智能手势 关闭", systemImage: "hand.tap.fill")
                        }
                    }
                    if ble.deviceModel.supportsAutoStart {
                        Button { run { try await ble.send(Cmd.autoStartEnable, note: "自动启动 开") } } label: {
                            Label("自动启动 开启", systemImage: "bolt")
                        }
                        Button { run { try await ble.send(Cmd.autoStartDisable, note: "自动启动 关") } } label: {
                            Label("自动启动 关闭", systemImage: "bolt.slash")
                        }
                    }
                }
            }

            if ble.deviceModel.supportsFlex {
                Section("Flex 设置（ILUMA i）") {
                    Button { run { try await ble.send(Cmd.flexPuffEnable, note: "FlexPuff 开") } } label: {
                        Label("FlexPuff 开启", systemImage: "wind")
                    }
                    Button { run { try await ble.send(Cmd.flexPuffDisable, note: "FlexPuff 关") } } label: {
                        Label("FlexPuff 关闭", systemImage: "wind")
                    }
                    Button { run { try await ble.send(Cmd.flexBatteryEco); try await ble.send(Cmd.loadFlexBattery, note: "FlexBattery 刷新") } } label: {
                        Label("FlexBattery 节能模式", systemImage: "leaf")
                    }
                    Button { run { try await ble.send(Cmd.flexBatteryPerformance); try await ble.send(Cmd.loadFlexBattery, note: "FlexBattery 刷新") } } label: {
                        Label("FlexBattery 性能模式", systemImage: "gauge")
                    }
                    Button { run { try await ble.send(Cmd.pauseModeEnable); try await ble.send(Cmd.loadPauseMode, note: "暂停模式 刷新") } } label: {
                        Label("暂停模式 开启", systemImage: "pause")
                    }
                    Button { run { try await ble.send(Cmd.pauseModeDisable); try await ble.send(Cmd.loadPauseMode, note: "暂停模式 刷新") } } label: {
                        Label("暂停模式 关闭", systemImage: "play")
                    }
                }
            }
        }
        .overlay {
            if busy { ProgressView().scaleEffect(1.3) }
        }
    }

    private func run(_ action: @escaping @MainActor () async throws -> Void) {
        busy = true
        Task {
            do { try await action() }
            catch { ble.handleFailure(error.localizedDescription) }
            busy = false
        }
    }
}

// MARK: - Data tab

@MainActor
struct DataTab: View {
    @ObservedObject var ble: BLEManager
    @State private var diagnostics: DiagnosticData?
    @State private var firmware: String = "--"
    @State private var productNumber: String = "--"
    @State private var flexPuff: Bool?
    @State private var autoStart: Bool?
    @State private var vibration: String = "--"
    @State private var rawFrames: [String] = []
    @State private var diagLines: [String] = []
    @State private var gotLife = false
    @State private var gotUsage = false
    @State private var lifeNote: String?
    @State private var usageNote: String?
    @State private var recordLines: [String] = []
    @State private var scanning = false
    @State private var refreshError: String = ""
    @State private var refreshing = false

    var body: some View {
        List {
            Section("设备信息") {
                InfoRow(title: "机型", value: ble.deviceModel.rawValue)
                InfoRow(title: "序列号", value: ble.deviceInfo.serialNumber ?? "--")
                InfoRow(title: "型号编号", value: ble.deviceInfo.modelNumber ?? "--")
                InfoRow(title: "软件版本", value: ble.deviceInfo.softwareRevision ?? "--")
                InfoRow(title: "厂商", value: ble.deviceInfo.manufacturer ?? "--")
                InfoRow(title: "产品号", value: productNumber)
                InfoRow(title: "固件", value: firmware)
            }

            Section("诊断数据") {
                InfoRow(
                    title: "累计抽吸数",
                    value: diagnostics?.totalPuffs.map(String.init) ?? lifeNote ?? "--"
                )
                InfoRow(
                    title: "使用天数",
                    value: diagnostics?.daysUsed.map(String.init) ?? usageNote ?? "--"
                )
                InfoRow(title: "电池电压", value: diagnostics?.batteryVoltage.map { String(format: "%.3f V", $0) } ?? "--")
                InfoRow(title: "GATT 电量", value: ble.batteryPercent.map { "\($0)%" } ?? "--")
            }

            Section("设置状态") {
                InfoRow(title: "FlexPuff", value: flexPuff.map { $0 ? "开启" : "关闭" } ?? "--")
                InfoRow(title: "自动启动", value: autoStart.map { $0 ? "开启" : "关闭" } ?? "--")
                InfoRow(title: "振动反馈", value: vibration)
            }

            Section {
                Button { Task { await refresh() } } label: {
                    HStack {
                        Label("刷新全部数据", systemImage: "arrow.clockwise")
                        if refreshing { Spacer(); ProgressView() }
                    }
                }
                .disabled(refreshing)
            }

            if !refreshError.isEmpty {
                Section("读取错误") {
                    Text(refreshError).font(.caption).foregroundStyle(.red)
                }
            }

            Section {
                Button { Task { await scanRecords() } } label: {
                    HStack {
                        Label("读取抽吸记录（0x00D）", systemImage: "list.number")
                        if scanning { Spacer(); ProgressView() }
                    }
                }
                .disabled(scanning || !ble.scpReady)
                if !recordLines.isEmpty {
                    ForEach(recordLines, id: \.self) { line in
                        Text(line).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                    }
                }
            } header: {
                Text("记录存储")
            } footer: {
                Text("ILUMA One 是 Mono 机型：holder 版命令（0x086/0x08B, param=1）实测只回状态码 0x02；device 版（param=0）与记录接口 cmd 0x00D 都已自动探过，结果见下方。")
                    .font(.caption2)
            }

            if !diagLines.isEmpty {
                Section("诊断载荷（如实呈现，未做过拟合）") {
                    ForEach(diagLines, id: \.self) { line in
                        Text(line).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                    }
                }
            }

            if !rawFrames.isEmpty {
                Section("原始响应帧（诊断用）") {
                    ForEach(rawFrames, id: \.self) { line in
                        Text(line).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                    }
                }
            }
        }
        .task {
            // TabView 切换会重复触发 .task；已有数据时不再自动刷新，避免并发与重复请求
            guard firmware == "--", productNumber == "--" else { return }
            for _ in 0..<50 {
                if ble.scpReady { break }
                try? await Task.sleep(nanoseconds: 100_000_000) // 0.1s
            }
            await refresh()
        }
    }

    /// 发一条命令并记录原始响应帧；返回 nil 表示这条失败，不影响其他项。
    private func ask(_ command: [UInt8], note: String, timeout: Double = 1.8) async -> Data? {
        do {
            let frame = try await ble.request(command, note: note, timeout: timeout)
            if let parsed = SCPFrame(frame) {
                rawFrames.append("\(note): \(parsed.hex)（\(parsed.summary)）")
            } else {
                rawFrames.append("\(note): \(frame.hexString)（CRC 校验失败）")
            }
            return frame
        } catch {
            rawFrames.append("\(note): 失败 — \(error.localizedDescription)")
            return nil
        }
    }

    /// 候选帧链：一条无应答、或者被设备回统一状态码 `02 00 00 00`（=这条不支持），
    /// 就换下一条；只有拿到实质载荷才算命中。
    /// 只发「读」命令，不带 0x40 写标志，不会改动设备状态。
    private func askAny(_ candidates: [[UInt8]], note: String, timeout: Double = 0.85) async -> Data? {
        var rejected: [String] = []
        var lastReject: Data?
        for (index, command) in candidates.enumerated() {
            do {
                let frame = try await ble.request(
                    command,
                    note: "\(note) 候选 \(index + 1)/\(candidates.count)",
                    timeout: timeout,
                    permissive: true
                )
                guard let parsed = SCPFrame(frame) else {
                    rawFrames.append("\(note) #\(index + 1): \(frame.hexString)（CRC 校验失败）")
                    continue
                }
                if SimpleParser.isStatusAck(parsed.payload) {
                    // 设备明确拒绝，继续试下一条（这正是上一版卡住的地方）
                    rejected.append("#\(index + 1) 被拒")
                    lastReject = frame
                    rawFrames.append("\(note) #\(index + 1) 被拒：\(parsed.hex)")
                    continue
                }
                let rej = rejected.isEmpty ? "" : "（前面 \(rejected.joined(separator: "、"))）"
                rawFrames.append("\(note): \(parsed.hex)（命中候选 \(index + 1)\(rej)，\(parsed.summary)）")
                return frame
            } catch {
                rejected.append("#\(index + 1) 无应答")
                continue
            }
        }
        if let lastReject {
            rawFrames.append("\(note): \(candidates.count) 条候选全被拒（\(rejected.joined(separator: "、"))）")
            return lastReject
        }
        rawFrames.append("\(note): 失败 — \(candidates.count) 条候选命令均无应答")
        return nil
    }

    private func appendPayloadLine(_ title: String, _ data: Data) {
        guard let frame = SCPFrame(data) else {
            diagLines.append("\(title): \(data.hexString)（CRC 校验失败）")
            return
        }
        let p = frame.payload
        diagLines.append("\(title)：\(frame.summary)")
        if p.isEmpty {
            diagLines.append("  载荷为空")
            return
        }
        diagLines.append("  HEX: \(PayloadScan.hex(p))")
        if p.count >= 2 {
            diagLines.append("  u16: \(PayloadScan.words(p))")
        }
    }

    /// holder 类命令（0x086 / 0x08B）在本机的应答性质：状态码 0x02 = 设备拒绝。
    private func replyNote(_ data: Data) -> String {
        guard let frame = SCPFrame(data) else { return "应答无法解析" }
        let p = frame.payload
        if SimpleParser.isStatusAck(p) {
            return "状态码 0x02（device/holder 版候选全部被拒）"
        }
        return "已应答 \(p.count) 字节，字段待定"
    }

    /// 记录存储扫描：官方 App 在 p4m3g2 / ILUMA One 上取抽吸数据走的就是这条路。
    /// 先按记录类型探一遍（同一 cmd 0x00D，只换载荷首字节），命中后再翻序号。
    private func scanRecords() async {
        if scanning { return }
        scanning = true
        defer { scanning = false }
        recordLines = []
        guard ble.scpReady else {
            recordLines = ["SCP 控制特征还没订阅好，先断开重连。"]
            return
        }

        var hitType: UInt8?
        for type in [RecordStore.puffType] + RecordStore.otherTypes {
            let cmd = RecordStore.frame(type: type, index: 0)
            guard let data = await askAny(
                [cmd],
                note: String(format: "记录 类型 0x%02X 序号 0", Int(type)),
                timeout: 0.9
            ) else { continue }
            guard let frame = SCPFrame(data) else { continue }
            let p = frame.payload

            recordLines.append(String(format: "类型 0x%02X → %@", Int(type), frame.summary))
            recordLines.append("  HEX: \(PayloadScan.hex(p))")
            if SimpleParser.isStatusAck(p) {
                recordLines.append("  状态码 0x02（拒绝）")
                continue
            }
            for line in RecordStore.describe(p) { recordLines.append("  \(line)") }
            if hitType == nil, p.count >= 4 { hitType = type }
        }

        guard let type = hitType else {
            recordLines.append("所有记录类型都没给出实质数据。")
            return
        }

        recordLines.append(String(format: "—— 类型 0x%02X 按序号翻页 ——", Int(type)))
        for index in 1..<12 {
            let cmd = RecordStore.frame(type: type, index: UInt16(index))
            guard let data = await askAny(
                [cmd],
                note: String(format: "记录 类型 0x%02X 序号 %d", Int(type), index),
                timeout: 0.9
            ) else {
                recordLines.append("#\(index)：无应答，停止")
                break
            }
            guard let frame = SCPFrame(data) else { continue }
            let p = frame.payload
            if SimpleParser.isStatusAck(p) {
                recordLines.append("#\(index)：状态码 0x02，停止")
                break
            }
            recordLines.append(
                "#\(index)：\(PayloadScan.hex(p))｜\(RecordStore.describe(p).joined(separator: "，"))"
            )
        }
    }

    private func refresh() async {        if refreshing { return }
        refreshing = true
        defer { refreshing = false }
        rawFrames = []
        diagLines = []
        gotLife = false
        gotUsage = false
        lifeNote = nil
        usageNote = nil
        refreshError = ""
        guard ble.scpReady else {
            refreshError = "SCP 控制特征尚未订阅成功，请断开重连后再试。"
            return
        }

        // 顺序很重要：先读设备一定会应答的项（固件 / 产品号 / 设置 / 电压），
        // 把可能不应答的诊断项放在最后，避免它们拖慢甚至带坏前面的稳定项。
        if let f = await ask(Cmd.loadStickFirmware, note: "固件") {
            firmware = (try? SimpleParser.firmware(f, holder: false)) ?? "解析失败"
        }
        if let f = await ask(Cmd.loadProductNumber, note: "产品号") {
            productNumber = (try? SimpleParser.productNumber(f, holder: false)) ?? "解析失败"
        }
        if ble.deviceModel.supportsFlex,
           let f = await ask(Cmd.loadFlexPuff, note: "FlexPuff") {
            flexPuff = try? SimpleParser.flexPuff(f)
        }
        if ble.deviceModel.supportsAutoStart,
           let f = await ask(Cmd.loadAutoStart, note: "自动启动") {
            autoStart = try? SimpleParser.autoStart(f)
        }
        if let f = await ask(Cmd.loadVibrationSettings, note: "振动设置"),
           let vib = try? SimpleParser.vibration(f) {
            vibration = [
                vib.heating ? "加热" : "", vib.starting ? "启动" : "",
                vib.puffEnd ? "抽吸结束" : "", vib.manualEnd ? "手动结束" : "",
            ].filter { !$0.isEmpty }.joined(separator: " / ")
        }

        // 诊断项：改用官方 SDK 的 P4/ILUMA 命令号现场拼帧（见 RawRead），
        // 每条走候选链，谁先应答用谁；应答只做如实呈现。
        var dframes: [Data] = []
        if let f = await ask(Cmd.loadBatteryVoltage, note: "电池电压", timeout: 1.2) {
            dframes.append(f)
        }
        if let f = await askAny(RawRead.telemetry, note: "生命数据 0x86") {
            dframes.append(f)
            gotLife = true
            lifeNote = replyNote(f)
            appendPayloadLine("生命数据", f)
        }
        if let f = await askAny(RawRead.usageDays, note: "使用记录 0x8B") {
            dframes.append(f)
            gotUsage = true
            usageNote = replyNote(f)
            appendPayloadLine("使用记录", f)
        }
        diagnostics = DiagnosticsParser.parse(dframes)

        // 记录存储自动探一遍：Mono 机型的抽吸数据只可能在这条通道上，
        // 一次刷新就把证据全打出来，不用再手动点按钮。
        await scanRecords()

        let failed = rawFrames.filter { $0.contains("失败") }.count
        refreshError = failed > 0 ? "\(failed) 项读取失败，详见下方原始响应帧。" : ""
    }
}

struct InfoRow: View {
    let title: String
    let value: String
    var body: some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(value).textSelection(.enabled)
        }
    }
}

// MARK: - Debug tab

@MainActor
struct DebugTab: View {
    @ObservedObject var ble: BLEManager
    @State private var filter = ""

    private var filtered: [BLEManager.LogEntry] {
        let entries = ble.log
        if filter.isEmpty { return entries }
        return entries.filter {
            $0.bytes.localizedCaseInsensitiveContains(filter)
                || $0.note.localizedCaseInsensitiveContains(filter)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                TextField("过滤 HEX 或标签", text: $filter)
                    .textFieldStyle(.roundedBorder)
                Button("清空") { ble.clearLog() }
                    .buttonStyle(.bordered)
            }
            .padding(.horizontal)

            ScrollViewReader { proxy in
                List {
                    ForEach(filtered) { entry in
                        HStack(alignment: .top, spacing: 8) {
                            Text(directionIcon(entry.direction))
                                .foregroundStyle(directionColor(entry.direction))
                                .frame(width: 18)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.bytes.isEmpty ? entry.note : entry.bytes)
                                    .font(.system(.caption, design: .monospaced))
                                    .textSelection(.enabled)
                                if !entry.bytes.isEmpty && !entry.note.isEmpty {
                                    Text(entry.note)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Text(timeString(entry.time))
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
                .listStyle(.plain)
                .onChange(of: ble.log.count) { _ in
                    if let last = filtered.last {
                        withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
            }
        }
    }

    private func directionIcon(_ d: BLEManager.LogEntry.Direction) -> String {
        switch d {
        case .tx: return "↑"
        case .rx: return "↓"
        case .info: return "·"
        case .error: return "!"
        }
    }

    private func directionColor(_ d: BLEManager.LogEntry.Direction) -> Color {
        switch d {
        case .tx: return .blue
        case .rx: return .green
        case .info: return .secondary
        case .error: return .red
        }
    }

    private func timeString(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        return f.string(from: date)
    }
}

#Preview {
    ContentView()
}
