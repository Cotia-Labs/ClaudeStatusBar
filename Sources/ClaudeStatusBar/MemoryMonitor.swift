import Darwin
import Foundation
import IOKit.ps

/// Pressão de memória reportada pelo kernel (`kern.memorystatus_vm_pressure_level`).
enum MemoryPressure: Equatable, Sendable {
    case normal
    case warning
    case critical

    var title: String {
        switch self {
        case .normal: return L("Normal")
        case .warning: return L("Warning")
        case .critical: return L("Critical")
        }
    }
}

/// Estado térmico reportado pelo macOS (`ProcessInfo.thermalState`).
enum ThermalLevel: Equatable, Sendable {
    case nominal
    case fair
    case serious
    case critical

    var title: String {
        switch self {
        case .nominal: return L("Cool")
        case .fair: return L("Warm")
        case .serious: return L("Hot")
        case .critical: return L("Critical")
        }
    }

    static var current: ThermalLevel {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return .nominal
        case .fair: return .fair
        case .serious: return .serious
        case .critical: return .critical
        @unknown default: return .nominal
        }
    }
}

/// Leitura instantânea da memória RAM e Swap do Mac seguindo a fórmula do Monitor
/// de Atividade: Memória do App (`internal - purgeable`) + Residente (`wire`) +
/// Compactada (`compressor`).
struct MemorySnapshot: Equatable, Sendable {
    let usedBytes: UInt64
    let totalBytes: UInt64
    let appBytes: UInt64
    let wiredBytes: UInt64
    let compressedBytes: UInt64
    let swapUsedBytes: UInt64
    let swapTotalBytes: UInt64
    let pressure: MemoryPressure

    private static let bytesPerGiB: Double = 1_073_741_824

    /// Fração utilizada, de 0 a 1.
    var fraction: Double {
        guard totalBytes > 0 else { return 0 }
        return min(1, max(0, Double(usedBytes) / Double(totalBytes)))
    }

    /// Percentual arredondado (0…100).
    var percent: Int {
        Int((fraction * 100).rounded())
    }

    var usedGB: Double { Double(usedBytes) / Self.bytesPerGiB }
    var totalGB: Double { Double(totalBytes) / Self.bytesPerGiB }
    var swapUsedGB: Double { Double(swapUsedBytes) / Self.bytesPerGiB }

    /// Texto compacto para o card expandido: ex. `"12.4/16 GB · 78%"`.
    var summary: String {
        String(format: "%.1f/%.0f GB · %d%%", usedGB, totalGB.rounded(), percent)
    }

    /// Consulta `host_statistics64` e `sysctlbyname` localmente, sem spawn de
    /// processos externos.
    static func current() -> MemorySnapshot? {
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }

        var pageSize: vm_size_t = 0
        guard host_page_size(host, &pageSize) == KERN_SUCCESS else { return nil }

        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride
        )
        let result: kern_return_t = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }

        let page = UInt64(pageSize)
        let appPages = stats.internal_page_count > stats.purgeable_count
            ? UInt64(stats.internal_page_count - stats.purgeable_count)
            : 0
        let wiredPages = UInt64(stats.wire_count)
        let compressedPages = UInt64(stats.compressor_page_count)

        let appBytes = appPages * page
        let wiredBytes = wiredPages * page
        let compressedBytes = compressedPages * page
        let totalBytes = ProcessInfo.processInfo.physicalMemory
        let usedBytes = min(totalBytes, appBytes + wiredBytes + compressedBytes)
        let swap = readSwapUsage()

        return MemorySnapshot(
            usedBytes: usedBytes,
            totalBytes: totalBytes,
            appBytes: appBytes,
            wiredBytes: wiredBytes,
            compressedBytes: compressedBytes,
            swapUsedBytes: swap.used,
            swapTotalBytes: swap.total,
            pressure: readPressure()
        )
    }

    private static func readSwapUsage() -> (used: UInt64, total: UInt64) {
        var swap = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        guard sysctlbyname("vm.swapusage", &swap, &size, nil, 0) == 0 else {
            return (0, 0)
        }
        return (swap.xsu_used, swap.xsu_total)
    }

    private static func readPressure() -> MemoryPressure {
        var level: Int32 = 1
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 else {
            return .normal
        }
        switch level {
        case 4: return .critical
        case 2: return .warning
        default: return .normal
        }
    }
}

/// Uso agregado de CPU (usuário + sistema + ociosidade) e médias de carga (1m/5m/15m).
struct CPUSnapshot: Equatable, Sendable {
    let userFraction: Double
    let systemFraction: Double
    let idleFraction: Double
    let coreCount: Int
    let load1: Double
    let load5: Double
    let load15: Double

    var totalFraction: Double {
        min(1, max(0, userFraction + systemFraction))
    }

    var percent: Int {
        Int((totalFraction * 100).rounded())
    }

    var userPercent: Int {
        Int((min(1, max(0, userFraction)) * 100).rounded())
    }

    var systemPercent: Int {
        Int((min(1, max(0, systemFraction)) * 100).rounded())
    }

    var loadSummary: String {
        String(format: "%.2f · %.2f · %.2f", load1, load5, load15)
    }
}

/// Capacidade e espaço livre do volume principal (`/`).
struct DiskSnapshot: Equatable, Sendable {
    let usedBytes: UInt64
    let totalBytes: UInt64
    let freeBytes: UInt64

    private static let bytesPerGiB: Double = 1_073_741_824

    var fraction: Double {
        guard totalBytes > 0 else { return 0 }
        return min(1, max(0, Double(usedBytes) / Double(totalBytes)))
    }

    var percent: Int {
        Int((fraction * 100).rounded())
    }

    var usedGB: Double { Double(usedBytes) / Self.bytesPerGiB }
    var totalGB: Double { Double(totalBytes) / Self.bytesPerGiB }
    var freeGB: Double { Double(freeBytes) / Self.bytesPerGiB }

    var summary: String {
        String(format: "%.0f/%.0f GB · %d%%", usedGB, totalGB, percent)
    }

    static func current() -> DiskSnapshot? {
        let keys: Set<URLResourceKey> = [
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeAvailableCapacityKey
        ]
        guard let values = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys),
              let total = values.volumeTotalCapacity, total > 0 else {
            return nil
        }
        let availableInt64 = values.volumeAvailableCapacityForImportantUsage
            ?? values.volumeAvailableCapacity.map(Int64.init)
            ?? 0
        let totalBytes = UInt64(total)
        let freeBytes = UInt64(max(0, min(Int64(total), availableInt64)))
        let usedBytes = totalBytes > freeBytes ? totalBytes - freeBytes : 0
        return DiskSnapshot(usedBytes: usedBytes, totalBytes: totalBytes, freeBytes: freeBytes)
    }
}

/// Bateria interna do MacBook via `IOKit.ps` (nil em Macs de mesa sem bateria).
struct BatterySnapshot: Equatable, Sendable {
    let percent: Int
    let isCharging: Bool
    let isPluggedIn: Bool
    let timeRemainingMinutes: Int?

    var fraction: Double {
        min(1, max(0, Double(percent) / 100))
    }

    var symbolName: String {
        if isCharging { return "battery.100percent.bolt" }
        switch percent {
        case 85...100: return "battery.100percent"
        case 60..<85: return "battery.75percent"
        case 35..<60: return "battery.50percent"
        case 15..<35: return "battery.25percent"
        default: return "battery.0percent"
        }
    }

    var shortStatus: String {
        if isCharging {
            if let mins = timeRemainingMinutes, mins > 0 {
                return "\(percent)% · \(formatDuration(mins))"
            }
            return "\(percent)% · \(L("Charging"))"
        }
        if isPluggedIn {
            return "\(percent)% · \(L("Plugged in"))"
        }
        if let mins = timeRemainingMinutes, mins > 0 {
            return "\(percent)% · \(formatDuration(mins))"
        }
        return "\(percent)%"
    }

    private func formatDuration(_ mins: Int) -> String {
        let h = mins / 60
        let m = mins % 60
        return h > 0 ? String(format: "%dh%02dm", h, m) : "\(m)m"
    }

    static func current() -> BatterySnapshot? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else {
            return nil
        }

        for source in list {
            guard let desc = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  let type = desc[kIOPSTypeKey] as? String,
                  type == kIOPSInternalBatteryType else {
                continue
            }
            let current = desc[kIOPSCurrentCapacityKey] as? Int ?? 0
            let maxCap = desc[kIOPSMaxCapacityKey] as? Int ?? 100
            let percent = maxCap > 0 ? min(100, max(0, Int((Double(current) / Double(maxCap) * 100).rounded()))) : current
            let isCharging = desc[kIOPSIsChargingKey] as? Bool ?? false
            let powerState = desc[kIOPSPowerSourceStateKey] as? String
            let isPluggedIn = powerState == kIOPSACPowerValue

            var timeRemaining: Int?
            if isCharging, let mins = desc[kIOPSTimeToFullChargeKey] as? Int, mins > 0 && mins < 6000 {
                timeRemaining = mins
            } else if !isPluggedIn, let mins = desc[kIOPSTimeToEmptyKey] as? Int, mins > 0 && mins < 6000 {
                timeRemaining = mins
            }

            return BatterySnapshot(
                percent: percent,
                isCharging: isCharging,
                isPluggedIn: isPluggedIn,
                timeRemainingMinutes: timeRemaining
            )
        }
        return nil
    }
}

/// Taxa instantânea de rede (download e upload agregados das interfaces ativas).
struct NetworkSnapshot: Equatable, Sendable {
    let downloadBytesPerSec: Double
    let uploadBytesPerSec: Double

    var downloadText: String { Self.formatRate(downloadBytesPerSec) }
    var uploadText: String { Self.formatRate(uploadBytesPerSec) }

    private static func formatRate(_ bytesPerSec: Double) -> String {
        let clamped = max(0, bytesPerSec)
        if clamped < 1024 {
            return "\(Int(clamped.rounded())) B/s"
        }
        let kb = clamped / 1024
        if kb < 1024 {
            return String(format: kb >= 100 ? "%.0f KB/s" : "%.1f KB/s", kb)
        }
        let mb = kb / 1024
        return String(format: mb >= 10 ? "%.1f MB/s" : "%.2f MB/s", mb)
    }
}

/// Processo consumidor de CPU/RAM listado no card de Métricas do Mac.
struct ProcessMetric: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let cpuPercent: Double
    let memoryMB: Double
}

/// Monitora memória RAM + Swap, CPU, disco, bateria, térmica e uptime do MacBook
/// em intervalos curtos, usando apenas APIs nativas do kernel e IOKit.
@MainActor
final class MemoryMonitor: ObservableObject {
    @Published private(set) var snapshot: MemorySnapshot?
    @Published private(set) var cpu: CPUSnapshot?
    @Published private(set) var cpuHistory: [Double] = []
    @Published private(set) var disk: DiskSnapshot?
    @Published private(set) var battery: BatterySnapshot?
    @Published private(set) var network: NetworkSnapshot?
    @Published private(set) var topProcesses: [ProcessMetric] = []
    @Published private(set) var thermal: ThermalLevel = .nominal
    @Published private(set) var uptimeSeconds: TimeInterval = 0

    private static let backgroundPollInterval: TimeInterval = 5
    private static let detailedPollInterval: TimeInterval = 3
    private static let maxHistorySamples = 20
    private var timer: Timer?
    private var previousCPUTicks: (user: UInt64, system: UInt64, idle: UInt64, nice: UInt64)?
    private var previousNetBytes: (rx: UInt64, tx: UInt64, date: Date)?
    private var pollCount = 0
    private var detailedViewCount = 0
    private var isDetailedMode: Bool { detailedViewCount > 0 }

    var uptimeText: String {
        let totalMinutes = max(0, Int(uptimeSeconds) / 60)
        let days = totalMinutes / 1440
        let hours = (totalMinutes % 1440) / 60
        let mins = totalMinutes % 60
        if days > 0 { return "\(days)d \(hours)h" }
        if hours > 0 { return "\(hours)h \(mins)m" }
        return "\(mins)m"
    }

    /// Inicia o polling (ou mantém rodando se já estiver ativo).
    func start() {
        refresh(includeDisk: isDetailedMode,
                includeProcesses: isDetailedMode,
                includeNetwork: isDetailedMode,
                includeBattery: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.refreshCPU()
        }
        guard timer == nil else { return }
        scheduleTimer()
    }

    /// Para o timer quando o modo está desligado.
    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// Sinaliza que uma view detalhada (popover, callout CPU/RAM ou notch expandido) está visível.
    func beginDetailedView() {
        let wasDetailed = isDetailedMode
        detailedViewCount += 1
        if !wasDetailed && isDetailedMode {
            if timer != nil {
                scheduleTimer()
            }
            refresh(includeDisk: true, includeProcesses: true, includeNetwork: true, includeBattery: true)
        }
    }

    /// Sinaliza o fechamento de uma view detalhada, retornando para polling leve em segundo plano.
    func endDetailedView() {
        let wasDetailed = isDetailedMode
        detailedViewCount = max(0, detailedViewCount - 1)
        if wasDetailed && !isDetailedMode && timer != nil {
            scheduleTimer()
        }
    }

    private func scheduleTimer() {
        timer?.invalidate()
        let interval = isDetailedMode ? Self.detailedPollInterval : Self.backgroundPollInterval
        let newTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.pollCount += 1
                if self.isDetailedMode {
                    self.refresh(includeDisk: self.pollCount % 10 == 0,
                                 includeProcesses: self.pollCount % 2 == 0,
                                 includeNetwork: true,
                                 includeBattery: true)
                } else {
                    self.refresh(includeDisk: false,
                                 includeProcesses: false,
                                 includeNetwork: false,
                                 includeBattery: self.pollCount % 6 == 0)
                }
            }
        }
        newTimer.tolerance = isDetailedMode ? 0.5 : 1.5
        timer = newTimer
    }

    /// Atualiza as métricas locais do MacBook.
    func refresh(includeDisk: Bool = false,
                 includeProcesses: Bool = false,
                 includeNetwork: Bool = false,
                 includeBattery: Bool = false) {
        if let latest = MemorySnapshot.current(), snapshot != latest {
            snapshot = latest
        }
        refreshCPU()
        if includeNetwork {
            refreshNetwork()
        }
        if includeBattery || battery == nil {
            let nextBattery = BatterySnapshot.current()
            if battery != nextBattery {
                battery = nextBattery
            }
        }
        let nextThermal = ThermalLevel.current
        if thermal != nextThermal {
            thermal = nextThermal
        }
        let newUptime = ProcessInfo.processInfo.systemUptime
        if Int(newUptime) / 60 != Int(uptimeSeconds) / 60 || uptimeSeconds == 0 {
            uptimeSeconds = newUptime
        }
        if includeDisk || (isDetailedMode && disk == nil) {
            let nextDisk = DiskSnapshot.current()
            if disk != nextDisk {
                disk = nextDisk
            }
        }
        if includeProcesses || (isDetailedMode && topProcesses.isEmpty) {
            refreshTopProcesses()
        }
    }

    private func refreshNetwork() {
        guard let totals = Self.readNetworkTotals() else { return }
        let now = Date()
        defer { previousNetBytes = (totals.rx, totals.tx, now) }
        guard let prev = previousNetBytes else {
            if network == nil {
                network = NetworkSnapshot(downloadBytesPerSec: 0, uploadBytesPerSec: 0)
            }
            return
        }
        let dt = now.timeIntervalSince(prev.date)
        guard dt >= 0.25 else { return }
        let rxDelta = totals.rx >= prev.rx ? Double(totals.rx - prev.rx) : 0
        let txDelta = totals.tx >= prev.tx ? Double(totals.tx - prev.tx) : 0
        let next = NetworkSnapshot(downloadBytesPerSec: rxDelta / dt, uploadBytesPerSec: txDelta / dt)
        if network != next {
            network = next
        }
    }

    private func refreshTopProcesses() {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let parsed = Self.readTopProcesses()
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.topProcesses != parsed {
                    self.topProcesses = parsed
                }
            }
        }
    }

    private static func readNetworkTotals() -> (rx: UInt64, tx: UInt64)? {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        var rx: UInt64 = 0
        var tx: UInt64 = 0
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let ptr = cursor {
            defer { cursor = ptr.pointee.ifa_next }
            guard let addr = ptr.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_LINK) else {
                continue
            }
            let flags = Int32(ptr.pointee.ifa_flags)
            guard (flags & IFF_UP) != 0,
                  (flags & IFF_RUNNING) != 0,
                  (flags & IFF_LOOPBACK) == 0,
                  let rawData = ptr.pointee.ifa_data else {
                continue
            }
            let data = rawData.assumingMemoryBound(to: if_data.self).pointee
            rx &+= UInt64(data.ifi_ibytes)
            tx &+= UInt64(data.ifi_obytes)
        }
        return (rx, tx)
    }

    private nonisolated static func readTopProcesses() -> [ProcessMetric] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-Aceo", "pcpu,rss,comm", "-r"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            return []
        }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0,
              let output = String(data: data, encoding: .utf8) else {
            return []
        }

        var results: [ProcessMetric] = []
        for line in output.split(separator: "\n").dropFirst() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let parts = trimmed.split(maxSplits: 2, omittingEmptySubsequences: true, whereSeparator: { $0.isWhitespace })
            guard parts.count == 3,
                  let cpu = Double(parts[0].replacingOccurrences(of: ",", with: ".")),
                  let rssKB = Double(parts[1]) else {
                continue
            }
            let command = URL(fileURLWithPath: String(parts[2])).lastPathComponent
            guard !command.isEmpty, command != "ps", (cpu >= 0.2 || rssKB >= 80_000) else {
                continue
            }
            let memMB = rssKB / 1024
            results.append(ProcessMetric(id: "\(results.count)-\(command)",
                                         name: command,
                                         cpuPercent: cpu,
                                         memoryMB: memMB))
            if results.count >= 3 { break }
        }
        return results
    }

    func refreshCPU() {
        guard let ticks = Self.readCPUTicks() else { return }
        var loads = [Double](repeating: 0, count: 3)
        _ = getloadavg(&loads, 3)

        defer { previousCPUTicks = (ticks.user, ticks.system, ticks.idle, ticks.nice) }
        guard let prev = previousCPUTicks else {
            if cpu == nil {
                cpu = CPUSnapshot(
                    userFraction: 0,
                    systemFraction: 0,
                    idleFraction: 1,
                    coreCount: ticks.cores,
                    load1: loads[0],
                    load5: loads[1],
                    load15: loads[2]
                )
            }
            return
        }

        let userDelta = Double(ticks.user &- prev.user) + Double(ticks.nice &- prev.nice)
        let sysDelta = Double(ticks.system &- prev.system)
        let idleDelta = Double(ticks.idle &- prev.idle)
        let totalDelta = max(1, userDelta + sysDelta + idleDelta)

        let next = CPUSnapshot(
            userFraction: min(1, max(0, userDelta / totalDelta)),
            systemFraction: min(1, max(0, sysDelta / totalDelta)),
            idleFraction: min(1, max(0, idleDelta / totalDelta)),
            coreCount: ticks.cores,
            load1: loads[0],
            load5: loads[1],
            load15: loads[2]
        )
        if cpu != next {
            cpu = next
        }
        cpuHistory.append(next.totalFraction)
        if cpuHistory.count > Self.maxHistorySamples {
            cpuHistory.removeFirst(cpuHistory.count - Self.maxHistorySamples)
        }
    }

    private static func readCPUTicks() -> (user: UInt64, system: UInt64, idle: UInt64, nice: UInt64, cores: Int)? {
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }

        var numCPUs: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var numCPUInfo: mach_msg_type_number_t = 0
        let result = host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &numCPUs, &cpuInfo, &numCPUInfo)
        guard result == KERN_SUCCESS, let cpuInfo else { return nil }
        defer {
            vm_deallocate(
                mach_task_self_,
                vm_address_t(bitPattern: cpuInfo),
                vm_size_t(Int(numCPUInfo) * MemoryLayout<integer_t>.stride)
            )
        }

        var user: UInt64 = 0
        var system: UInt64 = 0
        var idle: UInt64 = 0
        var nice: UInt64 = 0

        for i in 0..<Int(numCPUs) {
            let base = i * Int(CPU_STATE_MAX)
            user &+= UInt64(UInt32(bitPattern: cpuInfo[base + Int(CPU_STATE_USER)]))
            system &+= UInt64(UInt32(bitPattern: cpuInfo[base + Int(CPU_STATE_SYSTEM)]))
            idle &+= UInt64(UInt32(bitPattern: cpuInfo[base + Int(CPU_STATE_IDLE)]))
            nice &+= UInt64(UInt32(bitPattern: cpuInfo[base + Int(CPU_STATE_NICE)]))
        }
        return (user, system, idle, nice, Int(numCPUs))
    }
}
