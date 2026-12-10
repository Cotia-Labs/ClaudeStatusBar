import Darwin
import Foundation

/// Pressão de memória reportada pelo kernel (`kern.memorystatus_vm_pressure_level`).
enum MemoryPressure: Equatable, Sendable {
    case normal
    case warning
    case critical
}

/// Leitura instantânea da memória RAM do Mac seguindo a fórmula do Monitor de
/// Atividade: Memória do App (`internal - purgeable`) + Residente (`wire`) +
/// Compactada (`compressor`). Cache de arquivos fica de fora para não marcar ~95%
/// o tempo todo.
struct MemorySnapshot: Equatable, Sendable {
    let usedBytes: UInt64
    let totalBytes: UInt64
    let appBytes: UInt64
    let wiredBytes: UInt64
    let compressedBytes: UInt64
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

        return MemorySnapshot(
            usedBytes: usedBytes,
            totalBytes: totalBytes,
            appBytes: appBytes,
            wiredBytes: wiredBytes,
            compressedBytes: compressedBytes,
            pressure: readPressure()
        )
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

/// Monitora o uso de memória local em intervalos curtos enquanto a faixa do
/// notch estiver visível.
@MainActor
final class MemoryMonitor: ObservableObject {
    @Published private(set) var snapshot: MemorySnapshot?

    private static let pollInterval: TimeInterval = 3
    private var timer: Timer?

    /// Inicia o polling (ou mantém rodando se já estiver ativo).
    func start() {
        refresh()
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        timer?.tolerance = 0.5
    }

    /// Para o timer quando o notch está escondido ou a opção está desligada.
    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// Atualiza o snapshot atual se houver mudança perceptível.
    func refresh() {
        guard let latest = MemorySnapshot.current() else { return }
        if snapshot?.percent != latest.percent
            || snapshot?.pressure != latest.pressure
            || snapshot?.summary != latest.summary {
            snapshot = latest
        }
    }
}
