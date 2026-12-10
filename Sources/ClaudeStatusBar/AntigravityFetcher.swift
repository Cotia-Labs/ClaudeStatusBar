import Foundation

/// Snapshot das cotas do Google Antigravity obtido via `agy usage --json`.
struct AntigravityUsageSnapshot: Equatable, Sendable {
    struct Group: Equatable, Sendable {
        let name: String
        let fiveHour: UsageWindow?
        let weekly: UsageWindow?
    }

    let groups: [Group]

    /// Janela de sessão principal para o card compacto do notch: prioriza a
    /// janela de 5 horas mais utilizada entre os grupos, caindo para a semanal.
    var primarySession: UsageWindow? {
        let fiveHours = groups.compactMap(\.fiveHour)
        if let active = fiveHours.max(by: { $0.utilization < $1.utilization }) {
            return active
        }
        return groups.compactMap(\.weekly).max(by: { $0.utilization < $1.utilization })
    }

    /// Linhas prontas para o painel: janela de 5 h seguida da semanal por grupo.
    var rows: [(title: String, subtitle: String, window: UsageWindow)] {
        var result: [(String, String, UsageWindow)] = []
        for group in groups {
            if let fiveHour = group.fiveHour {
                result.append((group.name, L("5-hour window"), fiveHour))
            }
            if let weekly = group.weekly {
                result.append((group.name, L("Weekly"), weekly))
            }
        }
        return result
    }
}

/// Consulta a cota do Google Antigravity pelo comando documentado
/// `agy usage --json` do Antigravity CLI, reaproveitando o login local.
struct AntigravityFetcher: Sendable {
    enum FetchError: LocalizedError {
        case cliNotFound
        case failed(String)
        case timedOut
        case invalidOutput

        var errorDescription: String? {
            switch self {
            case .cliNotFound:
                return L("Antigravity CLI (agy) not found. Install it from antigravity.google.")
            case .failed(let detail):
                return detail
            case .timedOut:
                return L("Timed out reading Antigravity usage.")
            case .invalidOutput:
                return L("Could not read Antigravity usage. Run “agy” in Terminal to sign in.")
            }
        }
    }

    private static let commandTimeout: TimeInterval = 15

    /// Indica se o binário `agy` está instalado em algum caminho conhecido.
    static var isInstalled: Bool { findCLI() != nil }

    /// Localiza o binário `agy` mesmo quando o app é aberto pelo Finder/Spotlight
    /// (que não herda o `PATH` do shell do usuário).
    static func findCLI() -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        var candidates = [
            "\(home)/.local/bin/agy",
            "/opt/homebrew/bin/agy",
            "/usr/local/bin/agy",
            "\(home)/.antigravity/antigravity/bin/agy"
        ]
        if let pathEnv = ProcessInfo.processInfo.environment["PATH"] {
            for dir in pathEnv.split(separator: ":") {
                candidates.append("\(dir)/agy")
            }
        }
        var seen: Set<String> = []
        for path in candidates where seen.insert(path).inserted {
            if FileManager.default.isExecutableFile(atPath: path) {
                return path
            }
        }
        return nil
    }

    /// Executa `agy usage --json` fora da main thread e decodifica os grupos de cota.
    func fetch() async throws -> AntigravityUsageSnapshot {
        guard let binaryPath = Self.findCLI() else {
            throw FetchError.cliNotFound
        }

        let (stdout, stderr, exitCode) = try await runProcess(binaryPath: binaryPath)
        guard exitCode == 0 else {
            let message = String(data: stderr, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if message.isEmpty {
                throw FetchError.invalidOutput
            }
            throw FetchError.failed(message)
        }

        return try Self.parse(data: stdout)
    }

    /// Decodifica o JSON retornado por `agy usage --json`.
    /// O CLI reporta `remaining_fraction` (0…1 restante); aqui convertemos para
    /// `utilization` (0…100 usado) para manter a mesma semântica do Claude.
    static func parse(data: Data) throws -> AntigravityUsageSnapshot {
        let payload: RawResponse
        do {
            payload = try JSONDecoder().decode(RawResponse.self, from: data)
        } catch {
            throw FetchError.invalidOutput
        }

        guard payload.status?.uppercased() == "SUCCESS",
              let rawGroups = payload.command?.data?.groups else {
            throw FetchError.invalidOutput
        }

        let groups: [AntigravityUsageSnapshot.Group] = rawGroups.compactMap { group in
            var fiveHour: UsageWindow?
            var weekly: UsageWindow?

            for bucket in group.buckets {
                guard let remaining = bucket.remainingFraction else { continue }
                let usedPercent = min(max((1.0 - remaining) * 100.0, 0), 100)
                let resetDate = bucket.resetTime.flatMap(parseISO8601)
                let window = UsageWindow(utilization: usedPercent, resetsAt: resetDate)

                switch bucket.window?.lowercased() {
                case "5h":
                    fiveHour = window
                case "weekly", "7d":
                    weekly = window
                default:
                    if fiveHour == nil {
                        fiveHour = window
                    } else if weekly == nil {
                        weekly = window
                    }
                }
            }

            guard fiveHour != nil || weekly != nil else { return nil }
            return AntigravityUsageSnapshot.Group(
                name: group.name,
                fiveHour: fiveHour,
                weekly: weekly
            )
        }

        return AntigravityUsageSnapshot(groups: groups)
    }

    private func runProcess(binaryPath: String) async throws -> (Data, Data, Int32) {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                do {
                    let result = try Self.runProcessBlocking(binaryPath: binaryPath)
                    continuation.resume(returning: result)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private static func runProcessBlocking(binaryPath: String) throws -> (Data, Data, Int32) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: binaryPath)
        process.arguments = ["usage", "--json"]
        process.standardInput = FileHandle.nullDevice

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }

        try process.run()

        // Drena stdout e stderr em paralelo para evitar deadlock de buffer.
        let group = DispatchGroup()
        var stdoutData = Data()
        var stderrData = Data()

        group.enter()
        DispatchQueue.global(qos: .utility).async {
            stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }

        group.enter()
        DispatchQueue.global(qos: .utility).async {
            stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }

        if finished.wait(timeout: .now() + commandTimeout) == .timedOut {
            process.terminate()
            throw FetchError.timedOut
        }

        group.wait()
        return (stdoutData, stderrData, process.terminationStatus)
    }

    private static func parseISO8601(_ string: String) -> Date? {
        guard !string.isEmpty else { return nil }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: string) { return date }

        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: string)
    }
}

// MARK: - Payload JSON do `agy usage --json`

private struct RawResponse: Decodable {
    let status: String?
    let command: RawCommand?
}

private struct RawCommand: Decodable {
    let name: String?
    let data: RawData?
}

private struct RawData: Decodable {
    let groups: [RawGroup]?
}

private struct RawGroup: Decodable {
    let name: String
    let buckets: [RawBucket]
}

private struct RawBucket: Decodable {
    let id: String?
    let name: String?
    let window: String?
    let remainingFraction: Double?
    let resetTime: String?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case window
        case remainingFraction = "remaining_fraction"
        case resetTime = "reset_time"
    }
}
