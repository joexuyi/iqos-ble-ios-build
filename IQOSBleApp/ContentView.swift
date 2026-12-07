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
                        let isHigh = try SimpleParser.brightness(frame)
                        ble.addLog(.info, bytes: frame.hexString, note: "亮度: \(isHigh ? "高" : "低")")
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
                InfoRow(title: "累计抽吸数", value: diagnostics?.totalPuffs.map(String.init) ?? "--")
                InfoRow(title: "使用天数", value: diagnostics?.daysUsed.map(String.init) ?? "--")
                InfoRow(title: "电池电压", value: diagnostics?.batteryVoltage.map { String(format: "%.3f V", $0) } ?? "--")
                InfoRow(title: "GATT 电量", value: ble.batteryPercent.map { "\($0)%" } ?? "--")
            }

            Section("设置状态") {
                InfoRow(title: "FlexPuff", value: flexPuff.map { $0 ? "开启" : "关闭" } ?? "--")
                InfoRow(title: "自动启动", value: autoStart.map { $0 ? "开启" : "关闭" } ?? "--")
                InfoRow(title: "振动反馈", value: vibration)
            }

            Section {
                Button("刷新全部数据") { Task { await refresh() } }
            }
        }
        .task { await refresh() }
    }

    private func refresh() async {
        do {
            var frames: [Data] = []
            for command in Cmd.diagnosisSequence {
                frames.append(try await ble.request(command, note: "诊断数据"))
            }
            diagnostics = DiagnosticsParser.parse(frames)

            let fwFrame = try await ble.request(Cmd.loadStickFirmware, note: "读取固件")
            firmware = try SimpleParser.firmware(fwFrame, holder: false)

            let pnFrame = try await ble.request(Cmd.loadProductNumber, note: "读取产品号")
            productNumber = try SimpleParser.productNumber(pnFrame, holder: false)

            if ble.deviceModel.supportsFlex {
                let flexFrame = try await ble.request(Cmd.loadFlexPuff, note: "读取 FlexPuff")
                flexPuff = try SimpleParser.flexPuff(flexFrame)
            }
            if ble.deviceModel.supportsAutoStart {
                let autoFrame = try await ble.request(Cmd.loadAutoStart, note: "读取自动启动")
                autoStart = try SimpleParser.autoStart(autoFrame)
            }
            let vibFrame = try await ble.request(Cmd.loadVibrationSettings, note: "读取振动设置")
            let vib = try SimpleParser.vibration(vibFrame)
            vibration = [
                vib.heating ? "加热" : "", vib.starting ? "启动" : "",
                vib.puffEnd ? "抽吸结束" : "", vib.manualEnd ? "手动结束" : "",
            ].filter { !$0.isEmpty }.joined(separator: " / ")
        } catch {
            ble.handleFailure(error.localizedDescription)
        }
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
