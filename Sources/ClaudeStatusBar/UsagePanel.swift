import SwiftUI

/// Popover redesenhado em superfície escura fosca com textura dot-matrix,
/// anéis circulares de resumo, barras táteis por janela e status da plataforma.
struct UsagePanel: View {
    @ObservedObject var store: UsageStore
    @ObservedObject var memory: MemoryMonitor
    var onRefresh: () -> Void
    var onOpenMenu: (NSView) -> Void
    var onUpdate: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            header

            let hasSecond = AppLogin.second.isSignedIn
            claudeCard(title: hasSecond ? (store.email ?? L("Account 1")) : "Claude",
                       usage: store.usage,
                       error: store.usageError)

            if hasSecond {
                claudeCard(title: store.secondEmail ?? L("Account 2"),
                           usage: store.secondUsage,
                           error: store.secondError)
            }

            if store.showAntigravity {
                antigravityCard
            }

            if Preferences.showMemoryInNotch, let snapshot = memory.snapshot {
                macMetricsCard(snapshot)
            }

            if let update = store.availableUpdate {
                updateBanner(update)
            }

            statusFooter
        }
        .padding(12)
        .frame(width: 316)
        .background(
            ZStack {
                Color.obsidianSurface
                DotMatrixBackground(opacity: 0.08)
            }
        )
        .preferredColorScheme(.dark)
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 8) {
            Text(L("Plan usage limits"))
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white)
            Spacer()
            Button(action: onRefresh) {
                RefreshIcon(spinning: store.isRefreshing && !Preferences.reduceMotion)
                    .frame(width: 24, height: 24)
                    .background(Color.obsidianInset, in: Circle())
                    .overlay(Circle().stroke(Color.obsidianBorder, lineWidth: 0.75))
            }
            .buttonStyle(.plain)
            .help(L("Refresh now"))

            MenuButton(action: onOpenMenu)
                .frame(width: 24, height: 24)
                .background(Color.obsidianInset, in: Circle())
                .overlay(Circle().stroke(Color.obsidianBorder, lineWidth: 0.75))
        }
    }

    // MARK: - Cards por serviço

    private func claudeCard(title: String, usage: UsageSnapshot?, error: String?) -> some View {
        let session = usage?.session
        let tint: Color = error != nil ? .gray : .claudeOrange

        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 10) {
                CircularRingGauge(fraction: session?.fraction ?? 0,
                                  color: tint,
                                  size: 36,
                                  lineWidth: 3) {
                    ClaudeMascot(color: .white, pixel: 0.95)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let resetsAt = session?.resetsAt {
                        ResetLabel(date: resetsAt)
                    } else {
                        Text(L("5-hour window"))
                            .font(.system(size: 10))
                            .foregroundColor(.white.opacity(0.48))
                    }
                }

                Spacer()

                Text(session.map { "\(Int($0.utilization.rounded()))%" } ?? "–")
                    .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundColor(.white)
                    .contentTransition(.numericText())
            }

            if let usage {
                VStack(spacing: 9) {
                    ForEach(Array(usage.rows.enumerated()), id: \.offset) { _, row in
                        UsageRow(title: row.title,
                                 subtitle: row.subtitle,
                                 window: row.window,
                                 color: tint)
                    }
                    if let burn = store.claudeBurnRate {
                        burnRateBadge(burn, tint: tint)
                    }
                }
                .opacity(error == nil ? 1 : 0.55)
            } else if error == nil {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity)
            }

            if let error {
                errorBox(error, stale: usage != nil)
            }
        }
        .padding(12)
        .background(Color.obsidianInset, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.obsidianBorder, lineWidth: 0.75)
        )
    }

    private var antigravityCard: some View {
        let primary = store.antigravity?.primarySession
        let tint: Color = store.antigravityError != nil ? .gray : .antigravityMint

        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 10) {
                CircularRingGauge(fraction: primary?.fraction ?? 0,
                                  color: tint,
                                  size: 36,
                                  lineWidth: 3) {
                    AntigravityIcon(color: .white, size: 14)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text("Google Antigravity")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white)
                    if let resetsAt = primary?.resetsAt {
                        ResetLabel(date: resetsAt)
                    } else {
                        Text(L("5-hour window"))
                            .font(.system(size: 10))
                            .foregroundColor(.white.opacity(0.48))
                    }
                }

                Spacer()

                Text(primary.map { "\(Int($0.utilization.rounded()))%" } ?? "–")
                    .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundColor(.white)
                    .contentTransition(.numericText())
            }

            if let agy = store.antigravity, !agy.groups.isEmpty {
                VStack(spacing: 8) {
                    ForEach(Array(agy.groups.enumerated()), id: \.offset) { _, group in
                        antigravityGroupRow(group, color: tint)
                    }
                    if let burn = store.antigravityBurnRate {
                        burnRateBadge(burn, tint: tint)
                    }
                }
                .opacity(store.antigravityError == nil ? 1 : 0.55)
            } else if store.antigravityError == nil {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity)
            }

            if let error = store.antigravityError {
                errorBox(error, stale: store.antigravity != nil)
            }
        }
        .padding(10)
        .background(Color.obsidianInset, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.obsidianBorder, lineWidth: 0.75)
        )
    }

    private func antigravityGroupRow(_ group: AntigravityUsageSnapshot.Group, color: Color) -> some View {
        let primary = group.fiveHour ?? group.weekly
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(group.name)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.85))
                    .lineLimit(1)
                Spacer()
                if let primary {
                    Text(L("%d%% used", Int(primary.utilization.rounded())))
                        .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                        .foregroundColor(color)
                }
            }

            if let primary {
                TactileProgressBar(fraction: primary.fraction, color: color, height: 5)
            }

            HStack {
                if let weekly = group.weekly {
                    Text("\(L("Weekly")) \(Int(weekly.utilization.rounded()))%")
                        .font(.system(size: 9.5).monospacedDigit())
                        .foregroundColor(.white.opacity(0.45))
                }
                Spacer()
                if let resetsAt = primary?.resetsAt {
                    ResetLabel(date: resetsAt)
                }
            }
        }
    }

    private func macMetricsCard(_ snapshot: MemorySnapshot) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 7) {
                Image(systemName: "laptopcomputer")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(.cpuSky)
                Text(L("Mac metrics"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white)
                Spacer()
                HStack(spacing: 4) {
                    Circle()
                        .fill(thermalColor(memory.thermal))
                        .frame(width: 6, height: 6)
                    Text(memory.thermal.title)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.75))
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.white.opacity(0.06), in: Capsule())

                Text(memory.uptimeText)
                    .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                    .foregroundColor(.white.opacity(0.45))
            }

            HStack(spacing: 12) {
                HStack(spacing: 8) {
                    CircularRingGauge(fraction: memory.cpu?.totalFraction ?? 0,
                                      color: .cpuSky,
                                      size: 32,
                                      lineWidth: 2.8) {
                        Image(systemName: "cpu")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(.white)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(L("CPU"))
                            .font(.system(size: 9.5))
                            .foregroundColor(.white.opacity(0.5))
                        Text(memory.cpu.map { "\($0.percent)%" } ?? "–")
                            .font(.system(size: 15, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundColor(.white)
                        if let cpu = memory.cpu {
                            Text("\(L("User")) \(cpu.userPercent)% · \(L("System")) \(cpu.systemPercent)%")
                                .font(.system(size: 8.5).monospacedDigit())
                                .foregroundColor(.white.opacity(0.45))
                                .lineLimit(1)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Rectangle()
                    .fill(Color.white.opacity(0.08))
                    .frame(width: 1, height: 32)

                HStack(spacing: 8) {
                    CircularRingGauge(fraction: snapshot.fraction,
                                      color: .memoryAmber,
                                      size: 32,
                                      lineWidth: 2.8) {
                        Image(systemName: "memorychip")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(.white)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(L("Memory"))
                            .font(.system(size: 9.5))
                            .foregroundColor(.white.opacity(0.5))
                        Text("\(snapshot.percent)%")
                            .font(.system(size: 15, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundColor(.white)
                        Text(String(format: "%.1f/%.0f GB", snapshot.usedGB, snapshot.totalGB.rounded()))
                            .font(.system(size: 8.5).monospacedDigit())
                            .foregroundColor(.white.opacity(0.45))
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if memory.cpuHistory.count >= 2 {
                VStack(alignment: .leading, spacing: 3) {
                    MiniSparkline(values: memory.cpuHistory, color: .cpuSky, height: 22)
                    if let cpu = memory.cpu {
                        HStack {
                            Text(L("CPU load"))
                                .font(.system(size: 9))
                                .foregroundColor(.white.opacity(0.42))
                            Spacer()
                            Text(cpu.loadSummary)
                                .font(.system(size: 9, weight: .medium).monospacedDigit())
                                .foregroundColor(.white.opacity(0.55))
                        }
                    }
                }
            }

            HStack(spacing: 0) {
                memoryPillStat(L("App"), bytes: snapshot.appBytes)
                Spacer()
                memoryPillStat(L("Wired"), bytes: snapshot.wiredBytes)
                Spacer()
                memoryPillStat(L("Compressed"), bytes: snapshot.compressedBytes)
                Spacer()
                memoryPillStat(L("Swap"), bytes: snapshot.swapUsedBytes)
            }

            if memory.disk != nil || memory.battery != nil {
                Divider().background(Color.obsidianBorder)

                HStack(spacing: 10) {
                    if let disk = memory.disk {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 4) {
                                Image(systemName: "internaldrive")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundColor(.white.opacity(0.6))
                                Text(L("Disk"))
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundColor(.white.opacity(0.75))
                                Spacer()
                                Text(L("%@ free", String(format: "%.0fG", disk.freeGB)))
                                    .font(.system(size: 9, weight: .semibold).monospacedDigit())
                                    .foregroundColor(.antigravityMint)
                            }
                            TactileProgressBar(fraction: disk.fraction, color: .white.opacity(0.75), height: 4)
                        }
                        .frame(maxWidth: .infinity)
                    }

                    if let battery = memory.battery {
                        let batteryColor: Color = battery.isCharging ? .antigravityMint
                            : (battery.percent <= 20 ? .red : .memoryAmber)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 4) {
                                Image(systemName: battery.symbolName)
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundColor(batteryColor)
                                Text(L("Battery"))
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundColor(.white.opacity(0.75))
                                Spacer()
                                Text(battery.shortStatus)
                                    .font(.system(size: 9, weight: .semibold).monospacedDigit())
                                    .foregroundColor(batteryColor)
                                    .lineLimit(1)
                            }
                            TactileProgressBar(fraction: battery.fraction, color: batteryColor, height: 4)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }

            if let net = memory.network {
                HStack(spacing: 8) {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 9.5))
                            .foregroundColor(.antigravityMint)
                        Text(net.downloadText)
                            .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                            .foregroundColor(.white.opacity(0.78))
                    }
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 9.5))
                            .foregroundColor(.cpuSky)
                        Text(net.uploadText)
                            .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                            .foregroundColor(.white.opacity(0.78))
                    }
                    Spacer()
                    Text(L("Network"))
                        .font(.system(size: 9))
                        .foregroundColor(.white.opacity(0.42))
                }
            }

            if !memory.topProcesses.isEmpty {
                Divider().background(Color.obsidianBorder)
                VStack(alignment: .leading, spacing: 3.5) {
                    Text(L("Top processes"))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.55))
                    ForEach(memory.topProcesses) { proc in
                        HStack(spacing: 6) {
                            Text(proc.name)
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundColor(.white.opacity(0.84))
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Spacer()
                            Text(String(format: "%.1f%%", proc.cpuPercent))
                                .font(.system(size: 9, weight: .semibold).monospacedDigit())
                                .foregroundColor(.cpuSky)
                            Text(proc.memoryMB >= 1024
                                 ? String(format: "%.1fG", proc.memoryMB / 1024)
                                 : String(format: "%.0fM", proc.memoryMB))
                                .font(.system(size: 9, weight: .medium).monospacedDigit())
                                .foregroundColor(.white.opacity(0.52))
                                .frame(width: 36, alignment: .trailing)
                        }
                    }
                }
            }
        }
        .padding(11)
        .background(Color.obsidianInset, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.obsidianBorder, lineWidth: 0.75)
        )
    }

    private func memoryPillStat(_ label: String, bytes: UInt64) -> some View {
        let gb = Double(bytes) / 1_073_741_824
        return VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: 8.5))
                .foregroundColor(.white.opacity(0.42))
            Text(String(format: "%.1fG", gb))
                .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                .foregroundColor(.white.opacity(0.82))
        }
    }

    private func thermalColor(_ level: ThermalLevel) -> Color {
        switch level {
        case .nominal: return .antigravityMint
        case .fair: return .memoryAmber
        case .serious: return .claudeOrange
        case .critical: return .red
        }
    }

    private func burnRateBadge(_ burn: UsageStore.BurnRateEstimate, tint: Color) -> some View {
        let color: Color = burn.willHitLimitBeforeReset ? .memoryAmber : tint
        return HStack(spacing: 5) {
            Image(systemName: burn.willHitLimitBeforeReset ? "flame.fill" : "gauge.medium")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundColor(color)
            Text(burn.label)
                .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                .foregroundColor(.white.opacity(0.75))
            Spacer()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(color.opacity(0.11), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }

    // MARK: - Banners e rodapé

    private func errorBox(_ message: String, stale: Bool) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Color.memoryAmber)
                .font(.system(size: 11))
            VStack(alignment: .leading, spacing: 2) {
                Text(message)
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
                if let lastGood = store.lastGoodUpdate, stale {
                    Text(L("Showing data from %@.", Formatters.absolute(from: lastGood)))
                        .font(.system(size: 10))
                        .foregroundColor(.white.opacity(0.5))
                }
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.memoryAmber.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
    }

    private func updateBanner(_ update: UsageStore.AvailableUpdate) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.down.circle.fill").foregroundStyle(.blue)
            Text(L("Version %@ available", update.version))
                .font(.system(size: 11))
                .foregroundColor(.white)
            Spacer()
            Text(update.url == nil ? L("Install") : L("Download"))
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.blue)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.blue.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
        .contentShape(Rectangle())
        .onTapGesture(perform: onUpdate)
        .help(update.url == nil ? L("Install the update now") : L("Open the release on GitHub"))
    }

    private var statusFooter: some View {
        VStack(alignment: .leading, spacing: 6) {
            serviceStatus
            HStack(spacing: 4) {
                Text(AppInfo.displayName)
                Text(AppInfo.signature)
                Spacer()
                Text(AppInfo.versionLabel)
            }
            .font(.system(size: 10))
            .foregroundColor(.white.opacity(0.35))
            .contentShape(Rectangle())
            .onTapGesture { NSWorkspace.shared.open(AppInfo.publisherURL) }
            .help(L("Open the %@ repository", AppInfo.publisher))
        }
        .padding(.top, 2)
    }

    private var serviceStatus: some View {
        HStack(spacing: 6) {
            let severity = store.status.map { Severity.fromIndicator($0.status.indicator) } ?? .unknown
            Circle()
                .fill(severity.swiftUIColor)
                .frame(width: 7, height: 7)
            Text(store.status?.status.description ?? L("Status unavailable"))
                .font(.system(size: 11))
                .foregroundColor(.white.opacity(0.65))
                .lineLimit(1)
            Spacer()
            if let lastUpdate = store.lastUpdate {
                Text(Formatters.absolute(from: lastUpdate))
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundColor(.white.opacity(0.38))
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { NSWorkspace.shared.open(URL(string: "https://status.anthropic.com")!) }
    }
}

/// Uma janela de limite: rótulo, barra tátil e countdown ao vivo.
/// Renderiza já no valor atual ao abrir o popover (sem "saltar" de 0 na abertura)
/// e anima suavemente quando uma nova leitura chega.
private struct UsageRow: View {
    let title: String
    let subtitle: String
    let window: UsageWindow
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.85))
                    .lineLimit(1)
                Spacer()
                Text(L("%d%% used", Int(window.utilization.rounded())))
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    .foregroundColor(color)
                    .contentTransition(.numericText())
            }

            TactileProgressBar(fraction: window.fraction, color: color, height: 5)

            HStack {
                Text(subtitle)
                    .font(.system(size: 9.5))
                    .foregroundColor(.white.opacity(0.42))
                Spacer()
                if let resetsAt = window.resetsAt {
                    ResetLabel(date: resetsAt)
                }
            }
        }
    }
}

/// Ícone de atualização que gira via TimelineView sem vazar animações
/// `.repeatForever` para views vizinhas na abertura do popover.
private struct RefreshIcon: View {
    let spinning: Bool

    var body: some View {
        TimelineView(.animation(paused: !spinning)) { context in
            let angle = spinning
                ? context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.9) / 0.9 * 360
                : 0
            Image(systemName: "arrow.clockwise")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.white.opacity(0.75))
                .rotationEffect(.degrees(angle))
        }
    }
}

/// Atualiza a cada segundo para manter o countdown ao vivo.
private struct ResetLabel: View {
    let date: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = date.timeIntervalSince(context.date)
            Text(remaining > 0 && remaining < 12 * 3600
                 ? L("Resets in %@", Formatters.countdown(to: date, now: context.date))
                 : L("Resets %@", Formatters.absolute(from: date)))
                .font(.system(size: 9.5).monospacedDigit())
                .foregroundColor(.white.opacity(0.5))
        }
    }
}

/// Ponte para o NSMenu de opções, ancorado numa NSView real.
private struct MenuButton: NSViewRepresentable {
    let action: (NSView) -> Void

    func makeNSView(context: Context) -> NSButton {
        let button = NSButton(image: NSImage(systemSymbolName: "ellipsis",
                                             accessibilityDescription: L("Options"))!,
                              target: context.coordinator,
                              action: #selector(Coordinator.fire(_:)))
        button.isBordered = false
        button.contentTintColor = .white.withAlphaComponent(0.75)
        button.toolTip = L("Options")
        return button
    }

    func updateNSView(_ nsView: NSButton, context: Context) {
        context.coordinator.action = action
    }

    func makeCoordinator() -> Coordinator { Coordinator(action: action) }

    final class Coordinator {
        var action: (NSView) -> Void
        init(action: @escaping (NSView) -> Void) { self.action = action }
        @objc func fire(_ sender: NSButton) { action(sender) }
    }
}

extension Severity {
    var swiftUIColor: Color {
        switch self {
        case .operational: return .antigravityMint
        case .degraded: return .memoryAmber
        case .partialOutage: return .claudeOrange
        case .majorOutage: return Color(red: 1, green: 0.38, blue: 0.35)
        case .maintenance: return .blue
        case .unknown: return .gray
        }
    }
}
