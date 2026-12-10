import AppKit
import SwiftUI

/// Estúdio de personalização do mascote seguindo exatamente a linguagem visual
/// obsidian + dot-matrix do painel principal (`UsagePanel`).
@MainActor
final class MascotCustomizerController {
    private let monitor: ClaudeActivityMonitor
    private let onAppearanceChange: () -> Void
    private let onParachuteTest: () -> Void
    private let onHangTest: () -> Void
    private let onSitTest: () -> Void
    private let onAngryTest: () -> Void
    private let onStayStillChange: () -> Void
    private let onHangDurationChange: (TimeInterval) -> Void
    private let onOpenReminders: () -> Void
    private let onToggleHooks: () -> Bool

    private var window: NSWindow?

    init(monitor: ClaudeActivityMonitor,
         onAppearanceChange: @escaping () -> Void,
         onParachuteTest: @escaping () -> Void,
         onHangTest: @escaping () -> Void,
         onSitTest: @escaping () -> Void,
         onAngryTest: @escaping () -> Void,
         onStayStillChange: @escaping () -> Void,
         onHangDurationChange: @escaping (TimeInterval) -> Void,
         onOpenReminders: @escaping () -> Void,
         onToggleHooks: @escaping () -> Bool) {
        self.monitor = monitor
        self.onAppearanceChange = onAppearanceChange
        self.onParachuteTest = onParachuteTest
        self.onHangTest = onHangTest
        self.onSitTest = onSitTest
        self.onAngryTest = onAngryTest
        self.onStayStillChange = onStayStillChange
        self.onHangDurationChange = onHangDurationChange
        self.onOpenReminders = onOpenReminders
        self.onToggleHooks = onToggleHooks
    }

    func show() {
        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let view = MascotCustomizerView(
            monitor: monitor,
            onAppearanceChange: onAppearanceChange,
            onParachuteTest: onParachuteTest,
            onHangTest: onHangTest,
            onSitTest: onSitTest,
            onAngryTest: onAngryTest,
            onStayStillChange: onStayStillChange,
            onHangDurationChange: onHangDurationChange,
            onOpenReminders: onOpenReminders,
            onToggleHooks: onToggleHooks
        )
        let controller = NSHostingController(rootView: view)
        let win = NSWindow(contentViewController: controller)
        win.title = L("Mascot Studio")
        win.styleMask = [.titled, .closable, .fullSizeContentView]
        win.titlebarAppearsTransparent = true
        win.titleVisibility = .hidden
        win.isMovableByWindowBackground = true
        win.isReleasedWhenClosed = false
        win.appearance = NSAppearance(named: .darkAqua)
        win.backgroundColor = NSColor(red: 11 / 255, green: 12 / 255, blue: 14 / 255, alpha: 1)
        win.center()
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        window = win
    }
}

private enum CustomizerTab: String, CaseIterable, Identifiable {
    case style
    case head
    case face
    case extras

    var id: String { rawValue }

    var title: String {
        switch self {
        case .style: return L("Style")
        case .head: return L("Head")
        case .face: return L("Face")
        case .extras: return L("Extras")
        }
    }
}

private struct MascotCustomizerView: View {
    @ObservedObject var monitor: ClaudeActivityMonitor
    var onAppearanceChange: () -> Void
    var onParachuteTest: () -> Void
    var onHangTest: () -> Void
    var onSitTest: () -> Void
    var onAngryTest: () -> Void
    var onStayStillChange: () -> Void
    var onHangDurationChange: (TimeInterval) -> Void
    var onOpenReminders: () -> Void
    var onToggleHooks: () -> Bool

    @State private var appearance = Preferences.mascotAppearance
    @State private var previewActivity: MascotActivity = .walking
    @State private var facingLeft = false
    @State private var activeTab: CustomizerTab = .style
    @State private var stayStill = Preferences.desktopPetStayStill
    @State private var hangDuration = Preferences.desktopPetHangDuration
    @State private var hooksConnected = ClaudeHooksInstaller.isInstalled

    private let previewStates: [(title: String, activity: MascotActivity)] = [
        (L("Walk"), .walking),
        (L("Sit"), .sitting),
        (L("Hang"), .hanging),
        (L("Angry"), .angry),
        (L("Code"), .coding),
        (L("Think"), .thinking),
        (L("Ask"), .asking),
        (L("Delegate"), .delegating),
        (L("Rocket"), .celebrating),
        (L("Parachute"), .parachuting)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            header
            stageCard
            wardrobeCard
            behaviorCard
            hooksCard
            statusFooter
        }
        .padding(.top, 28)
        .padding(.horizontal, 14)
        .padding(.bottom, 12)
        .frame(width: 396)
        .background(
            ZStack {
                Color.obsidianSurface
                DotMatrixBackground(opacity: 0.08)
            }
        )
        .preferredColorScheme(.dark)
        .onChange(of: appearance) { newValue in
            Preferences.mascotAppearance = newValue
            onAppearanceChange()
        }
    }

    // MARK: - Header (espelhando UsagePanel)

    private var header: some View {
        HStack(spacing: 10) {
            CircularRingGauge(fraction: 1.0,
                              color: appearance.bodyColor.color,
                              size: 32,
                              lineWidth: 2.6) {
                ClaudeMascot(color: .white, pixel: 0.85)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(L("Mascot Studio"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
                Text(outfitSubtitle)
                    .font(.system(size: 10))
                    .foregroundColor(.white.opacity(0.48))
                    .lineLimit(1)
            }

            Spacer()

            Button(action: onOpenReminders) {
                Image(systemName: "bell.badge")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.memoryAmber)
                    .frame(width: 26, height: 26)
                    .background(Color.obsidianInset, in: Circle())
                    .overlay(Circle().stroke(Color.obsidianBorder, lineWidth: 0.75))
            }
            .buttonStyle(.plain)
            .help(L("Mascot reminders"))

            Button(action: randomizeAppearance) {
                Image(systemName: "shuffle")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.78))
                    .frame(width: 26, height: 26)
                    .background(Color.obsidianInset, in: Circle())
                    .overlay(Circle().stroke(Color.obsidianBorder, lineWidth: 0.75))
            }
            .buttonStyle(.plain)
            .help(L("Randomize"))

            Button(action: resetAppearance) {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.78))
                    .frame(width: 26, height: 26)
                    .background(Color.obsidianInset, in: Circle())
                    .overlay(Circle().stroke(Color.obsidianBorder, lineWidth: 0.75))
            }
            .buttonStyle(.plain)
            .help(L("Reset"))
        }
    }

    private var outfitSubtitle: String {
        let parts = [
            appearance.bodyColor.title,
            appearance.hat == .none ? nil : appearance.hat.title,
            appearance.eyewear == .none ? nil : appearance.eyewear.title,
            appearance.extra == .none ? nil : appearance.extra.title
        ].compactMap { $0 }
        return parts.joined(separator: " · ")
    }

    // MARK: - Palco ao vivo

    private var stageCard: some View {
        VStack(spacing: 9) {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Color.black.opacity(0.55))
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .stroke(Color.obsidianBorder, lineWidth: 0.75)
                    )

                DotMatrixBackground(opacity: 0.11)
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

                Circle()
                    .fill(
                        RadialGradient(
                            colors: [appearance.bodyColor.color.opacity(0.20), .clear],
                            center: .center,
                            startRadius: 4,
                            endRadius: 68
                        )
                    )
                    .frame(width: 136, height: 110)

                HStack(spacing: 16) {
                    PixelMascotSprite(
                        appearance: appearance,
                        activity: previewActivity,
                        facingLeft: facingLeft,
                        pixel: 3.2
                    )

                    if previewActivity == .delegating {
                        SubagentBotSprite(
                            style: .cyanBot,
                            parachuting: false,
                            pixel: 2.5
                        )
                        .transition(.scale.combined(with: .opacity))
                    }
                }

                // Botão discreto para espelhar esquerda/direita e inspecionar capas/mochilas
                VStack {
                    HStack {
                        Spacer()
                        Button {
                            facingLeft.toggle()
                        } label: {
                            Image(systemName: "arrow.left.and.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(.white.opacity(0.75))
                                .frame(width: 24, height: 24)
                                .background(Color.obsidianSurface.opacity(0.85), in: Circle())
                                .overlay(Circle().stroke(Color.obsidianBorder, lineWidth: 0.75))
                        }
                        .buttonStyle(.plain)
                        .help(L("Flip direction"))
                    }
                    Spacer()
                }
                .padding(8)
            }
            .frame(height: 114)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(previewStates, id: \.title) { item in
                        let selected = previewActivity == item.activity
                        Button {
                            triggerPreview(item.activity)
                        } label: {
                            Text(item.title)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(selected ? .black : .white.opacity(0.78))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4.5)
                                .background(selected ? Color.claudeOrange : Color.white.opacity(0.06), in: Capsule())
                                .overlay(
                                    Capsule().stroke(selected ? Color.clear : Color.obsidianBorder, lineWidth: 0.75)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(10)
        .background(Color.obsidianInset, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.obsidianBorder, lineWidth: 0.75)
        )
    }

    // MARK: - Guarda-roupa com abas (altura fixa para não pular a janela)

    private var wardrobeCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 4) {
                ForEach(CustomizerTab.allCases) { tab in
                    let selected = activeTab == tab
                    Button {
                        activeTab = tab
                    } label: {
                        Text(tab.title)
                            .font(.system(size: 11, weight: selected ? .semibold : .medium))
                            .foregroundColor(selected ? .white : .white.opacity(0.58))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5.5)
                            .background(
                                selected ? Color.white.opacity(0.11) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(selected ? Color.obsidianBorder : Color.clear, lineWidth: 0.75)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            Group {
                switch activeTab {
                case .style:
                    styleTab
                case .head:
                    hatTab
                case .face:
                    eyewearTab
                case .extras:
                    extrasTab
                }
            }
            .frame(height: 236, alignment: .top)
        }
        .padding(10)
        .background(Color.obsidianInset, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.obsidianBorder, lineWidth: 0.75)
        )
    }

    private var styleTab: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                // Cores do corpo (10 presets)
                VStack(alignment: .leading, spacing: 7) {
                    Text(L("Mascot color"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.58))

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 9) {
                        ForEach(MascotColorPreset.allCases) { preset in
                            let selected = appearance.bodyColor == preset
                            Button {
                                appearance.bodyColor = preset
                            } label: {
                                Circle()
                                    .fill(preset.color)
                                    .frame(width: 22, height: 22)
                                    .overlay(
                                        Circle()
                                            .stroke(Color.white, lineWidth: selected ? 2 : 0)
                                            .padding(-3)
                                    )
                                    .shadow(color: preset.color.opacity(selected ? 0.5 : 0), radius: 5)
                            }
                            .buttonStyle(.plain)
                            .help(preset.title)
                        }
                    }
                }

                // Cor de destaque dos acessórios
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text(L("Accessory color"))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(.white.opacity(0.58))
                        Spacer()
                        if !appearance.usesAccentColor {
                            Text(L("Applies to caps, wizard, cape…"))
                                .font(.system(size: 9.5))
                                .foregroundColor(.white.opacity(0.35))
                        }
                    }

                    HStack(spacing: 11) {
                        ForEach(MascotAccessoryColor.allCases) { accent in
                            let selected = appearance.hatColor == accent
                            Button {
                                appearance.hatColor = accent
                            } label: {
                                Circle()
                                    .fill(accent.color)
                                    .frame(width: 19, height: 19)
                                    .overlay(
                                        Circle()
                                            .stroke(Color.white, lineWidth: selected ? 2 : 0)
                                            .padding(-3)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .opacity(appearance.usesAccentColor ? 1 : 0.45)
                }

                // Combos prontos em 1 clique
                VStack(alignment: .leading, spacing: 7) {
                    Text(L("Presets"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.58))

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
                        ForEach(MascotPreset.all) { preset in
                            let selected = appearance == preset.appearance
                            Button {
                                appearance = preset.appearance
                            } label: {
                                Text(preset.title)
                                    .font(.system(size: 10, weight: selected ? .semibold : .medium))
                                    .foregroundColor(selected ? .black : .white.opacity(0.84))
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 5.5)
                                    .background(
                                        selected ? Color.claudeOrange : Color.white.opacity(0.05),
                                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .stroke(selected ? Color.clear : Color.obsidianBorder, lineWidth: 0.75)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var hatTab: some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 3), spacing: 7) {
                ForEach(MascotHat.allCases) { hat in
                    var sample = appearance
                    sample.hat = hat
                    return wardrobeTile(
                        title: hat.title,
                        selected: appearance.hat == hat,
                        sample: sample
                    ) {
                        appearance.hat = hat
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var eyewearTab: some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 3), spacing: 7) {
                ForEach(MascotEyewear.allCases) { eyewear in
                    var sample = appearance
                    sample.eyewear = eyewear
                    return wardrobeTile(
                        title: eyewear.title,
                        selected: appearance.eyewear == eyewear,
                        sample: sample
                    ) {
                        appearance.eyewear = eyewear
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var extrasTab: some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 3), spacing: 7) {
                ForEach(MascotExtra.allCases) { extra in
                    var sample = appearance
                    sample.extra = extra
                    return wardrobeTile(
                        title: extra.title,
                        selected: appearance.extra == extra,
                        sample: sample
                    ) {
                        appearance.extra = extra
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func wardrobeTile(
        title: String,
        selected: Bool,
        sample: MascotAppearance,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                PixelMascotSprite(
                    appearance: sample,
                    activity: .idle,
                    facingLeft: false,
                    pixel: 1.0,
                    animated: false
                )
                .frame(height: 28)

                Text(title)
                    .font(.system(size: 10, weight: selected ? .semibold : .medium))
                    .foregroundColor(selected ? .white : .white.opacity(0.75))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .padding(.horizontal, 4)
            .background(
                selected ? Color.claudeOrange.opacity(0.16) : Color.white.opacity(0.035),
                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(selected ? Color.claudeOrange : Color.obsidianBorder,
                            lineWidth: selected ? 1.25 : 0.75)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Comportamento (ficar quieto + tempo pendurado no topo)

    private var behaviorCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: stayStill ? "pause.circle.fill" : "figure.walk")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(stayStill ? .claudeOrange : .white.opacity(0.65))
                Text(L("Stay still"))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(.white)
                Spacer()
                Button {
                    stayStill.toggle()
                    Preferences.desktopPetStayStill = stayStill
                    onStayStillChange()
                } label: {
                    Text(stayStill ? L("On") : L("Off"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(stayStill ? .black : .white.opacity(0.78))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(stayStill ? Color.claudeOrange : Color.white.opacity(0.1), in: Capsule())
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 6) {
                Image(systemName: "arrow.up.to.line")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(.white.opacity(0.6))
                Text(L("Hang timer"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.82))
                Spacer(minLength: 4)
                HStack(spacing: 4) {
                    ForEach(Preferences.hangDurationChoices, id: \.self) { choice in
                        let selected = abs(hangDuration - choice) < 0.5
                        Button {
                            hangDuration = choice
                            Preferences.desktopPetHangDuration = choice
                            onHangDurationChange(choice)
                        } label: {
                            Text(shortDurationLabel(choice))
                                .font(.system(size: 9.5, weight: selected ? .semibold : .medium, design: .rounded))
                                .foregroundColor(selected ? .black : .white.opacity(0.75))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(selected ? Color.claudeOrange : Color.white.opacity(0.08),
                                            in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(10)
        .background(Color.obsidianInset, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.obsidianBorder, lineWidth: 0.75)
        )
    }

    private func shortDurationLabel(_ duration: TimeInterval) -> String {
        if duration <= 0 { return "∞" }
        if duration < 60 { return "\(Int(duration))s" }
        return "\(Int(duration / 60))m"
    }

    // MARK: - Hooks & Rodapé (igual ao UsagePanel)

    private var hooksCard: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(hooksConnected ? Color.antigravityMint : Color.white.opacity(0.28))
                .frame(width: 7, height: 7)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(L("Claude Code Hooks"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(.white)
                Text(hooksConnected
                     ? L("Live coding, subagents & popups active")
                     : L("Connect to react live to Claude Code"))
                    .font(.system(size: 10))
                    .foregroundColor(.white.opacity(0.52))
            }

            Spacer()

            Button {
                hooksConnected = onToggleHooks()
            } label: {
                Text(hooksConnected ? L("Disconnect") : L("Connect"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(hooksConnected ? .white.opacity(0.85) : .black)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(hooksConnected ? Color.white.opacity(0.1) : Color.antigravityMint,
                                in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .background(Color.obsidianInset, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.obsidianBorder, lineWidth: 0.75)
        )
    }

    private var statusFooter: some View {
        HStack(spacing: 4) {
            Text(AppInfo.displayName)
            Text(AppInfo.signature)
            Spacer()
            Text(AppInfo.versionLabel)
        }
        .font(.system(size: 10))
        .foregroundColor(.white.opacity(0.35))
        .padding(.horizontal, 2)
    }

    // MARK: - Ações

    private func triggerPreview(_ activity: MascotActivity) {
        previewActivity = activity
        switch activity {
        case .walking, .idle:
            monitor.demoIdle()
        case .coding:
            monitor.demoCoding()
        case .thinking:
            monitor.activity = .thinking
            monitor.setStatus(action: L("Thinking"),
                              detail: L("Analyzing prompt…"),
                              symbol: "sparkles",
                              accent: .amber)
        case .asking:
            monitor.demoQuestion()
        case .delegating:
            monitor.demoSubagent()
        case .celebrating:
            monitor.demoCelebrate()
        case .parachuting:
            onParachuteTest()
        case .hanging:
            onHangTest()
        case .sitting:
            onSitTest()
        case .angry:
            onAngryTest()
        case .reading:
            monitor.activity = .reading
            monitor.setStatus(action: L("Reading"),
                              detail: "DesktopPetOverlay.swift",
                              symbol: "doc.text",
                              accent: .sky)
        }
    }

    private func randomizeAppearance() {
        appearance = MascotAppearance(
            bodyColor: MascotColorPreset.allCases.randomElement() ?? .claudeOrange,
            hat: MascotHat.allCases.randomElement() ?? .none,
            hatColor: MascotAccessoryColor.allCases.randomElement() ?? .royalBlue,
            eyewear: MascotEyewear.allCases.randomElement() ?? .none,
            extra: MascotExtra.allCases.randomElement() ?? .none
        )
    }

    private func resetAppearance() {
        appearance = MascotAppearance()
    }
}
