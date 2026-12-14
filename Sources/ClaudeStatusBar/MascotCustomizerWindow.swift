import AppKit
import SwiftUI

/// Estúdio de personalização e configurações do mascote em layout split de duas colunas,
/// seguindo o mesmo sistema visual obsidian + hairline + acentos do `UsagePanel`.
@MainActor
final class MascotCustomizerController: NSObject, NSWindowDelegate {
    private let monitor: ClaudeActivityMonitor
    private let pomodoro: PomodoroManager
    private let progress: MascotProgressStore
    private let onAppearanceChange: () -> Void
    private let onMovementStyleChange: () -> Void
    private let onParachuteTest: () -> Void
    private let onHangTest: () -> Void
    private let onSitTest: () -> Void
    private let onPerchWindowTest: () -> Void
    private let onAngryTest: () -> Void
    private let onShootTest: () -> Void
    private let onStayStillChange: () -> Void
    private let onHangDurationChange: (TimeInterval) -> Void
    private let onOpenReminders: () -> Void
    private let onPreviewPose: (MascotActivity) -> Void
    private let onEnsurePetVisible: () -> Void
    private let onHotKeysChanged: () -> Void
    private let onSuspendHotKeys: (Bool) -> Void
    private let onSettingsImported: () -> Void
    private let onToggleHooks: () -> Bool

    private var window: NSWindow?

    init(monitor: ClaudeActivityMonitor,
         pomodoro: PomodoroManager,
         progress: MascotProgressStore,
         onAppearanceChange: @escaping () -> Void,
         onMovementStyleChange: @escaping () -> Void,
         onParachuteTest: @escaping () -> Void,
         onHangTest: @escaping () -> Void,
         onSitTest: @escaping () -> Void,
         onPerchWindowTest: @escaping () -> Void,
         onAngryTest: @escaping () -> Void,
         onShootTest: @escaping () -> Void,
         onStayStillChange: @escaping () -> Void,
         onHangDurationChange: @escaping (TimeInterval) -> Void,
         onOpenReminders: @escaping () -> Void,
         onPreviewPose: @escaping (MascotActivity) -> Void,
         onEnsurePetVisible: @escaping () -> Void,
         onHotKeysChanged: @escaping () -> Void,
         onSuspendHotKeys: @escaping (Bool) -> Void,
         onSettingsImported: @escaping () -> Void,
         onToggleHooks: @escaping () -> Bool) {
        self.monitor = monitor
        self.pomodoro = pomodoro
        self.progress = progress
        self.onAppearanceChange = onAppearanceChange
        self.onMovementStyleChange = onMovementStyleChange
        self.onParachuteTest = onParachuteTest
        self.onHangTest = onHangTest
        self.onSitTest = onSitTest
        self.onPerchWindowTest = onPerchWindowTest
        self.onAngryTest = onAngryTest
        self.onShootTest = onShootTest
        self.onStayStillChange = onStayStillChange
        self.onHangDurationChange = onHangDurationChange
        self.onOpenReminders = onOpenReminders
        self.onPreviewPose = onPreviewPose
        self.onEnsurePetVisible = onEnsurePetVisible
        self.onHotKeysChanged = onHotKeysChanged
        self.onSuspendHotKeys = onSuspendHotKeys
        self.onSettingsImported = onSettingsImported
        self.onToggleHooks = onToggleHooks
        super.init()
    }

    func show() {
        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let view = MascotCustomizerView(
            monitor: monitor,
            pomodoro: pomodoro,
            progress: progress,
            onAppearanceChange: onAppearanceChange,
            onMovementStyleChange: onMovementStyleChange,
            onParachuteTest: onParachuteTest,
            onHangTest: onHangTest,
            onSitTest: onSitTest,
            onPerchWindowTest: onPerchWindowTest,
            onAngryTest: onAngryTest,
            onShootTest: onShootTest,
            onStayStillChange: onStayStillChange,
            onHangDurationChange: onHangDurationChange,
            onOpenReminders: onOpenReminders,
            onPreviewPose: onPreviewPose,
            onEnsurePetVisible: onEnsurePetVisible,
            onHotKeysChanged: onHotKeysChanged,
            onSuspendHotKeys: onSuspendHotKeys,
            onSettingsImported: onSettingsImported,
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
        win.delegate = self
        win.appearance = NSAppearance(named: .darkAqua)
        win.backgroundColor = NSColor(red: 11 / 255, green: 12 / 255, blue: 14 / 255, alpha: 1)
        win.center()
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        window = win
    }

    func windowWillClose(_ notification: Notification) {
        window?.contentViewController = nil
        window = nil
    }
}

// MARK: - Seções e abas

private enum StudioSection: String, CaseIterable, Identifiable {
    case appearance
    case behavior
    case animations
    case shortcuts

    var id: String { rawValue }

    var title: String {
        switch self {
        case .appearance: return L("Appearance")
        case .behavior: return L("Behavior")
        case .animations: return L("Animations")
        case .shortcuts: return L("Shortcuts")
        }
    }

    var symbol: String {
        switch self {
        case .appearance: return "paintpalette"
        case .behavior: return "slider.horizontal.3"
        case .animations: return "sparkles"
        case .shortcuts: return "command"
        }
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

    var countBadge: String? {
        switch self {
        case .style: return nil
        case .head: return "\(MascotHat.allCases.count)"
        case .face: return "\(MascotEyewear.allCases.count)"
        case .extras: return "\(MascotExtra.allCases.count)"
        }
    }
}

private struct AnimationPoseItem: Identifiable {
    let title: String
    let symbol: String
    let activity: MascotActivity
    var id: String { "\(activity)-\(title)" }
}

// MARK: - View principal

private struct MascotCustomizerView: View {
    @ObservedObject var monitor: ClaudeActivityMonitor
    @ObservedObject var pomodoro: PomodoroManager
    @ObservedObject var progress: MascotProgressStore
    var onAppearanceChange: () -> Void
    var onMovementStyleChange: () -> Void
    var onParachuteTest: () -> Void
    var onHangTest: () -> Void
    var onSitTest: () -> Void
    var onPerchWindowTest: () -> Void
    var onAngryTest: () -> Void
    var onShootTest: () -> Void
    var onStayStillChange: () -> Void
    var onHangDurationChange: (TimeInterval) -> Void
    var onOpenReminders: () -> Void
    var onPreviewPose: (MascotActivity) -> Void
    var onEnsurePetVisible: () -> Void
    var onHotKeysChanged: () -> Void
    var onSuspendHotKeys: (Bool) -> Void
    var onSettingsImported: () -> Void
    var onToggleHooks: () -> Bool

    @State private var appearance = Preferences.mascotAppearance
    @State private var previewActivity: MascotActivity = .walking
    @State private var facingLeft = false
    @State private var activeSection: StudioSection = .appearance
    @State private var activeTab: CustomizerTab = .style

    @State private var stayStill = Preferences.desktopPetStayStill
    @State private var mascotScale = Preferences.mascotScale
    @State private var walkSpeed = Preferences.mascotWalkSpeed
    @State private var sitOnActiveWindow = Preferences.mascotSitOnActiveWindow
    @State private var hangDuration = Preferences.desktopPetHangDuration
    @State private var macReactions = Preferences.mascotHardwareReactions
    @State private var sleepIdleMinutes = Preferences.mascotSleepIdleMinutes
    @State private var musicMode = Preferences.mascotMusicMode
    @State private var mascotSounds = Preferences.mascotSoundsEnabled
    @State private var focusMinutes = Preferences.pomodoroFocusMinutes
    @State private var breakMinutes = Preferences.pomodoroBreakMinutes
    @State private var distractionGuard = Preferences.distractionGuardEnabled
    @State private var distractionApps = Preferences.distractionAppsRaw
    @State private var hooksConnected = ClaudeHooksInstaller.isInstalled
    @State private var hotKeyBindings: [HotKeyAction: HotKeyBinding] = Dictionary(
        uniqueKeysWithValues: HotKeyAction.allCases.map { ($0, Preferences.hotKeyBinding(for: $0)) }
    )
    @State private var savedLooks = Preferences.savedMascotLooks
    @State private var isAddingLook = false
    @State private var newLookName = ""
    @State private var backupNotice: (text: String, isError: Bool)?
    @State private var recordingAction: HotKeyAction?
    @State private var keyMonitor: Any?

    private let sleepIdleChoices: [Int] = [0, 5, 15, 30]

    private let movementPoses: [AnimationPoseItem] = [
        AnimationPoseItem(title: L("Walk"), symbol: "figure.walk", activity: .walking),
        AnimationPoseItem(title: L("Sit"), symbol: "dock.rectangle", activity: .sitting),
        AnimationPoseItem(title: L("Hang"), symbol: "arrow.up.to.line", activity: .hanging),
        AnimationPoseItem(title: L("Parachute"), symbol: "wind", activity: .parachuting)
    ]

    private let claudeLivePoses: [AnimationPoseItem] = [
        AnimationPoseItem(title: L("Code"), symbol: "chevron.left.forwardslash.chevron.right", activity: .coding),
        AnimationPoseItem(title: L("Think"), symbol: "sparkles", activity: .thinking),
        AnimationPoseItem(title: L("Ask"), symbol: "questionmark.bubble", activity: .asking),
        AnimationPoseItem(title: L("Delegate"), symbol: "cpu", activity: .delegating),
        AnimationPoseItem(title: L("Rocket"), symbol: "flame", activity: .celebrating)
    ]

    private let reactionPoses: [AnimationPoseItem] = [
        AnimationPoseItem(title: L("Focus"), symbol: "timer", activity: .focusing),
        AnimationPoseItem(title: L("Sleep"), symbol: "moon.zzz", activity: .sleeping),
        AnimationPoseItem(title: L("Sweat"), symbol: "drop", activity: .sweating),
        AnimationPoseItem(title: L("Low battery"), symbol: "battery.25", activity: .lowBattery),
        AnimationPoseItem(title: L("Pet"), symbol: "heart", activity: .petting),
        AnimationPoseItem(title: L("Dizzy"), symbol: "tornado", activity: .dizzy),
        AnimationPoseItem(title: L("Angry"), symbol: "bolt.fill", activity: .angry),
        AnimationPoseItem(title: L("Shoot"), symbol: "scope", activity: .shooting),
        AnimationPoseItem(title: L("Dance"), symbol: "music.note", activity: .dancing)
    ]

    var body: some View {
        HStack(spacing: 0) {
            sidebarStage
            Rectangle()
                .fill(Color.obsidianBorder)
                .frame(width: 1)
            workspaceColumn
        }
        .frame(width: 720, height: 540)
        .background(Color.obsidianSurface)
        .preferredColorScheme(.dark)
        .onAppear(perform: syncFromPreferences)
        .onDisappear { stopRecordingHotKey() }
        .onChange(of: activeSection) { _ in
            stopRecordingHotKey()
        }
        .onChange(of: appearance) { newValue in
            Preferences.mascotAppearance = newValue
            onAppearanceChange()
        }
    }

    // MARK: - Coluna Esquerda (Palco ao Vivo)

    private var sidebarStage: some View {
        VStack(alignment: .leading, spacing: 10) {
            sidebarHeader
            heroStageCanvas
            buildSummaryCard
            LevelProgressPill(progress: progress)
            quickActionBar
            Spacer(minLength: 2)
            sidebarFooter
        }
        .padding(.top, 36)
        .padding(.horizontal, 14)
        .padding(.bottom, 12)
        .frame(width: 244)
        .frame(maxHeight: .infinity)
        .background(Color.black.opacity(0.28))
    }

    private var sidebarHeader: some View {
        HStack(spacing: 9) {
            CircularRingGauge(fraction: 1.0,
                              color: appearance.bodyColor.color,
                              size: 30,
                              lineWidth: 2.4) {
                ClaudeMascot(color: .white, pixel: 0.8)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(L("Mascot Studio"))
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(.white)

                HStack(spacing: 5) {
                    Circle()
                        .fill(hooksConnected ? Color.antigravityMint : Color.white.opacity(0.32))
                        .frame(width: 6, height: 6)
                    Text(hooksConnected ? L("Hooks active") : L("Local mode"))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.white.opacity(hooksConnected ? 0.82 : 0.48))
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var heroStageCanvas: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.black.opacity(0.62))

            DotMatrixBackground(opacity: 0.12)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            Circle()
                .fill(
                    RadialGradient(
                        colors: [appearance.bodyColor.color.opacity(0.18), .clear],
                        center: .center,
                        startRadius: 6,
                        endRadius: 84
                    )
                )
                .frame(width: 176, height: 150)

            VStack {
                Spacer()
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [.clear, .white.opacity(0.16), .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(height: 1)
                    .padding(.horizontal, 26)
                    .padding(.bottom, 28)
            }

            HStack(spacing: 14) {
                PixelMascotSprite(
                    appearance: appearance,
                    activity: previewActivity,
                    facingLeft: facingLeft,
                    pixel: 3.7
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
            .padding(.top, 8)

            VStack {
                HStack(spacing: 6) {
                    Text(activePoseTitle)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.82))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(Color.obsidianSurface.opacity(0.85), in: Capsule())
                        .overlay(Capsule().stroke(Color.obsidianBorder, lineWidth: 0.75))

                    Spacer()

                    StudioIconCircleButton(symbol: "arrow.left.and.right",
                                           helpText: L("Flip direction")) {
                        facingLeft.toggle()
                    }
                }
                Spacer()
            }
            .padding(8)
        }
        .frame(height: 174)
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.obsidianBorder, lineWidth: 0.75)
        )
    }

    private var buildSummaryCard: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)],
                  alignment: .leading,
                  spacing: 7) {
            summarySlot(label: L("Color"), value: appearance.bodyColor.title)
            summarySlot(label: L("Head"), value: appearance.hat.title)
            summarySlot(label: L("Face"), value: appearance.eyewear.title)
            summarySlot(label: L("Extra"), value: appearance.extra.title)
        }
        .padding(10)
        .background(Color.obsidianInset, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(Color.obsidianBorder, lineWidth: 0.75)
        )
    }

    private func summarySlot(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 1.5) {
            Text(label)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundColor(.white.opacity(0.45))
            Text(value)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundColor(.white.opacity(0.92))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var quickActionBar: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                StudioSecondaryButton(title: L("Randomize"), symbol: "shuffle", action: randomizeAppearance)
                StudioSecondaryButton(title: L("Reset"), symbol: "arrow.counterclockwise", action: resetAppearance)
            }

            let reminderKey = hotKeyBindings[.quickReminder]
            StudioActionButton(
                title: L("Mascot reminders"),
                symbol: "bell.badge",
                symbolColor: .memoryAmber,
                shortcut: (reminderKey?.isEnabled ?? true) ? (reminderKey?.displayString ?? "⌥⌘R") : "",
                action: onOpenReminders
            )
        }
    }

    private var sidebarFooter: some View {
        HStack(spacing: 4) {
            Text(AppInfo.displayName)
            Spacer()
            Text(AppInfo.versionLabel)
        }
        .font(.system(size: 10))
        .foregroundColor(.white.opacity(0.32))
        .padding(.horizontal, 2)
    }

    // MARK: - Coluna Direita (Workspace de Configuração)

    private var workspaceColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            workspaceSectionBar
                .padding(.top, 16)
                .padding(.horizontal, 16)
                .padding(.bottom, 12)

            Rectangle()
                .fill(Color.obsidianBorder.opacity(0.75))
                .frame(height: 1)

            Group {
                switch activeSection {
                case .appearance:
                    appearanceWorkspace
                case .behavior:
                    behaviorWorkspace
                case .animations:
                    animationsWorkspace
                case .shortcuts:
                    shortcutsWorkspace
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            ZStack {
                Color.obsidianSurface
                DotMatrixBackground(opacity: 0.06)
            }
        )
    }

    private var workspaceSectionBar: some View {
        HStack(spacing: 4) {
            ForEach(StudioSection.allCases) { section in
                let selected = activeSection == section
                SectionTabButton(
                    title: section.title,
                    symbol: section.symbol,
                    selected: selected
                ) {
                    if Preferences.reduceMotion {
                        activeSection = section
                    } else {
                        withAnimation(.easeOut(duration: 0.16)) {
                            activeSection = section
                        }
                    }
                }
            }
        }
        .padding(3)
        .background(Color.black.opacity(0.38), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.obsidianBorder, lineWidth: 0.75)
        )
    }

    // MARK: - Workspace 1: Aparência

    private var appearanceWorkspace: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                ForEach(CustomizerTab.allCases) { tab in
                    AppearanceSubTabButton(
                        title: tab.title,
                        countBadge: tab.countBadge,
                        selected: activeTab == tab
                    ) {
                        activeTab = tab
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 12)
            .padding(.horizontal, 16)

            Group {
                switch activeTab {
                case .style:
                    styleTab
                case .head:
                    wardrobeGrid(items: MascotHat.allCases,
                                 selection: appearance.hat,
                                 title: \.title) { sample, hat in
                        var copy = sample
                        copy.hat = hat
                        return copy
                    } onSelect: { appearance.hat = $0 }
                case .face:
                    wardrobeGrid(items: MascotEyewear.allCases,
                                 selection: appearance.eyewear,
                                 title: \.title) { sample, eyewear in
                        var copy = sample
                        copy.eyewear = eyewear
                        return copy
                    } onSelect: { appearance.eyewear = $0 }
                case .extras:
                    wardrobeGrid(items: MascotExtra.allCases,
                                 selection: appearance.extra,
                                 title: \.title) { sample, extra in
                        var copy = sample
                        copy.extra = extra
                        return copy
                    } onSelect: { appearance.extra = $0 }
                }
            }
        }
    }

    private var styleTab: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                // Cor do corpo
                settingsGroupCard {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(L("Mascot color"))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(.white.opacity(0.72))
                            Spacer()
                            Text(appearance.bodyColor.title)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundColor(.white.opacity(0.82))
                        }

                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 5), spacing: 10) {
                            ForEach(MascotColorPreset.allCases) { preset in
                                ColorSwatchButton(
                                    color: preset.color,
                                    size: 26,
                                    selected: appearance.bodyColor == preset,
                                    helpText: preset.title
                                ) {
                                    appearance.bodyColor = preset
                                }
                            }
                        }
                    }
                }

                // Cor de destaque dos acessórios
                settingsGroupCard {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(L("Accessory color"))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(.white.opacity(0.72))
                            Spacer()
                            if !appearance.usesAccentColor {
                                Text(L("Applies to caps, wizard, cape…"))
                                    .font(.system(size: 9.5))
                                    .foregroundColor(.white.opacity(0.42))
                            }
                        }

                        HStack(spacing: 14) {
                            ForEach(MascotAccessoryColor.allCases) { accent in
                                ColorSwatchButton(
                                    color: accent.color,
                                    size: 21,
                                    selected: appearance.hatColor == accent,
                                    helpText: nil
                                ) {
                                    appearance.hatColor = accent
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        .opacity(appearance.usesAccentColor ? 1 : 0.45)
                    }
                }

                // Meus Looks (perfis salvos pelo usuário)
                settingsGroupCard {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(L("My Looks"))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(.white.opacity(0.72))
                            Spacer()
                            Button {
                                isAddingLook.toggle()
                                newLookName = ""
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: isAddingLook ? "xmark" : "plus")
                                        .font(.system(size: 9, weight: .bold))
                                    Text(isAddingLook ? L("Cancel") : L("Save current"))
                                        .font(.system(size: 10, weight: .semibold))
                                }
                                .foregroundColor(isAddingLook ? .white.opacity(0.65) : .claudeOrange)
                            }
                            .buttonStyle(.plain)
                        }

                        if isAddingLook {
                            HStack(spacing: 6) {
                                TextField(L("Look name…"), text: $newLookName)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 11))
                                    .foregroundColor(.white.opacity(0.92))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5.5)
                                    .background(Color.black.opacity(0.35),
                                                in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .stroke(Color.obsidianBorder, lineWidth: 0.75)
                                    )
                                    .onSubmit(saveCurrentLook)

                                Button(action: saveCurrentLook) {
                                    Text(L("Save"))
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundColor(.black)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5.5)
                                        .background(Color.claudeOrange, in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        if savedLooks.isEmpty && !isAddingLook {
                            Text(L("Save your favorite combinations for 1-click switching"))
                                .font(.system(size: 10))
                                .foregroundColor(.white.opacity(0.45))
                        } else if !savedLooks.isEmpty {
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 7) {
                                ForEach(savedLooks) { look in
                                    SavedLookChipButton(
                                        look: look,
                                        selected: appearance == look.appearance,
                                        onSelect: { appearance = look.appearance },
                                        onDelete: { deleteSavedLook(look) }
                                    )
                                }
                            }
                        }
                    }
                }

                // Presets completos
                settingsGroupCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(L("Presets"))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white.opacity(0.72))

                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 7) {
                            ForEach(MascotPreset.all) { preset in
                                PresetChipButton(
                                    preset: preset,
                                    selected: appearance == preset.appearance
                                ) {
                                    appearance = preset.appearance
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
    }

    private func wardrobeGrid<Item: Identifiable & Hashable>(
        items: [Item],
        selection: Item,
        title: KeyPath<Item, String>,
        applying: @escaping (MascotAppearance, Item) -> MascotAppearance,
        onSelect: @escaping (Item) -> Void
    ) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach(items) { item in
                    let sample = applying(appearance, item)
                    WardrobeTileButton(
                        title: item[keyPath: title],
                        selected: selection == item,
                        sample: sample
                    ) {
                        onSelect(item)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
    }

    // MARK: - Workspace 2: Comportamento (macOS Settings)

    private var behaviorWorkspace: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                settingsSection(title: L("Movement & Desk")) {
                    VStack(spacing: 0) {
                        settingsToggleRow(
                            title: L("Stay still"),
                            subtitle: L("Pause autonomous walking on the desktop"),
                            isOn: Binding(
                                get: { stayStill },
                                set: { newValue in
                                    stayStill = newValue
                                    Preferences.desktopPetStayStill = newValue
                                    onStayStillChange()
                                }
                            )
                        )

                        settingsDivider

                        settingsPickerRow(
                            title: L("Mascot size"),
                            subtitle: nil,
                            options: MascotScale.allCases.map { ($0, $0.title) },
                            isSelected: { mascotScale == $0 }
                        ) { scale in
                            mascotScale = scale
                            Preferences.mascotScale = scale
                            onMovementStyleChange()
                        }

                        settingsDivider

                        settingsPickerRow(
                            title: L("Walk speed"),
                            subtitle: nil,
                            options: MascotWalkSpeed.allCases.map { ($0, $0.title) },
                            isSelected: { walkSpeed == $0 }
                        ) { speed in
                            walkSpeed = speed
                            Preferences.mascotWalkSpeed = speed
                        }

                        settingsDivider

                        settingsToggleRow(
                            title: L("Sit on active window"),
                            subtitle: L("Perch on the top edge of your active window"),
                            isOn: Binding(
                                get: { sitOnActiveWindow },
                                set: { newValue in
                                    sitOnActiveWindow = newValue
                                    Preferences.mascotSitOnActiveWindow = newValue
                                    if newValue {
                                        onPerchWindowTest()
                                    } else {
                                        onMovementStyleChange()
                                    }
                                }
                            )
                        )

                        settingsDivider

                        settingsPickerRow(
                            title: L("Top hang timer"),
                            subtitle: L("Countdown before parachute drop"),
                            stacked: true,
                            options: Preferences.hangDurationChoices.map { choice in
                                (choice, shortDurationLabel(choice))
                            },
                            isSelected: { abs(hangDuration - $0) < 0.5 }
                        ) { choice in
                            hangDuration = choice
                            Preferences.desktopPetHangDuration = choice
                            onHangDurationChange(choice)
                        }
                    }
                }

                settingsSection(title: L("Reactions & Audio")) {
                    VStack(spacing: 0) {
                        settingsToggleRow(
                            title: L("React to Mac hardware"),
                            subtitle: L("Sweat on high CPU, warn on low battery, nap when idle"),
                            isOn: Binding(
                                get: { macReactions },
                                set: { newValue in
                                    macReactions = newValue
                                    Preferences.mascotHardwareReactions = newValue
                                }
                            )
                        )

                        settingsDivider

                        settingsPickerRow(
                            title: L("Idle sleep delay"),
                            subtitle: L("Minutes before mascot takes a nap"),
                            stacked: true,
                            options: sleepIdleChoices.map { minutes in
                                (minutes, minutes == 0 ? L("Off") : "\(minutes)m")
                            },
                            isSelected: { sleepIdleMinutes == $0 }
                        ) { minutes in
                            sleepIdleMinutes = minutes
                            Preferences.mascotSleepIdleMinutes = minutes
                        }
                        .opacity(macReactions ? 1 : 0.42)
                        .disabled(!macReactions)

                        settingsDivider

                        settingsToggleRow(
                            title: L("Music mode"),
                            subtitle: L("Dance with headphones when Spotify or Apple Music plays"),
                            isOn: Binding(
                                get: { musicMode },
                                set: { newValue in
                                    musicMode = newValue
                                    Preferences.mascotMusicMode = newValue
                                    onMovementStyleChange()
                                }
                            )
                        )

                        settingsDivider

                        settingsToggleRow(
                            title: L("Mascot sound effects"),
                            subtitle: L("Subtle system sounds for jumps, reminders & Pomodoro"),
                            isOn: Binding(
                                get: { mascotSounds },
                                set: { newValue in
                                    mascotSounds = newValue
                                    Preferences.mascotSoundsEnabled = newValue
                                }
                            )
                        )
                    }
                }

                settingsSection(title: L("Focus Mode (Pomodoro)")) {
                    VStack(spacing: 0) {
                        PomodoroControlRow(
                            pomodoro: pomodoro,
                            focusMinutes: focusMinutes,
                            breakMinutes: breakMinutes,
                            onEnsurePetVisible: onEnsurePetVisible
                        )

                        settingsDivider

                        settingsPickerRow(
                            title: L("Focus duration"),
                            subtitle: nil,
                            options: Preferences.pomodoroFocusChoices.map { ($0, "\($0)m") },
                            isSelected: { focusMinutes == $0 }
                        ) { minutes in
                            focusMinutes = minutes
                            Preferences.pomodoroFocusMinutes = minutes
                        }

                        settingsDivider

                        settingsPickerRow(
                            title: L("Break duration"),
                            subtitle: nil,
                            options: Preferences.pomodoroBreakChoices.map { ($0, "\($0)m") },
                            isSelected: { breakMinutes == $0 }
                        ) { minutes in
                            breakMinutes = minutes
                            Preferences.pomodoroBreakMinutes = minutes
                        }

                        settingsDivider

                        settingsToggleRow(
                            title: L("Distraction guard"),
                            subtitle: L("Alert when switching to watched apps during focus"),
                            isOn: Binding(
                                get: { distractionGuard },
                                set: { newValue in
                                    distractionGuard = newValue
                                    Preferences.distractionGuardEnabled = newValue
                                }
                            )
                        )

                        if distractionGuard {
                            settingsDivider

                            VStack(alignment: .leading, spacing: 5) {
                                Text(L("Watched apps (comma-separated)"))
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(.white.opacity(0.55))
                                TextField("Discord, Slack, WhatsApp…", text: $distractionApps)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 11))
                                    .foregroundColor(.white.opacity(0.92))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 6)
                                    .background(Color.black.opacity(0.35),
                                                in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .stroke(Color.obsidianBorder, lineWidth: 0.75)
                                    )
                                    .onChange(of: distractionApps) { newValue in
                                        Preferences.distractionAppsRaw = newValue
                                    }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                        }
                    }
                }

                settingsSection(title: L("Progress & Focus Streak")) {
                    ProgressStreakCard(progress: progress)
                }

                settingsSection(title: L("Integrations")) {
                    HStack(spacing: 10) {
                        Circle()
                            .fill(hooksConnected ? Color.antigravityMint : Color.white.opacity(0.28))
                            .frame(width: 7, height: 7)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(L("Claude Code Hooks"))
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundColor(.white)
                            Text(hooksConnected
                                 ? L("Live coding, subagents & popups active")
                                 : L("Connect to react live to Claude Code"))
                                .font(.system(size: 10))
                                .foregroundColor(.white.opacity(0.55))
                        }

                        Spacer()

                        HooksActionButton(connected: hooksConnected) {
                            hooksConnected = onToggleHooks()
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                }

                settingsSection(title: L("Backup & Restore")) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(L("Export or import looks, shortcuts, reminders and preferences as JSON"))
                            .font(.system(size: 10))
                            .foregroundColor(.white.opacity(0.55))
                            .fixedSize(horizontal: false, vertical: true)

                        HStack(spacing: 8) {
                            StudioSecondaryButton(title: L("Export JSON…"), symbol: "square.and.arrow.up") {
                                switch SettingsBackupManager.exportWithPanel() {
                                case .exported(let name):
                                    backupNotice = (L("Exported %@", name), false)
                                case .failed(let msg):
                                    backupNotice = (msg, true)
                                case .cancelled, .imported:
                                    break
                                }
                            }

                            StudioSecondaryButton(title: L("Import JSON…"), symbol: "square.and.arrow.down") {
                                switch SettingsBackupManager.importWithPanel() {
                                case .imported(let name):
                                    syncFromPreferences()
                                    onSettingsImported()
                                    backupNotice = (L("Imported %@", name), false)
                                case .failed(let msg):
                                    backupNotice = (msg, true)
                                case .cancelled, .exported:
                                    break
                                }
                            }
                        }

                        if let notice = backupNotice {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(notice.isError ? Color.red : Color.antigravityMint)
                                    .frame(width: 5.5, height: 5.5)
                                Text(notice.text)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(notice.isError ? .red : .antigravityMint)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                        }
                    }
                    .padding(12)
                }
            }
            .padding(16)
        }
    }

    // MARK: - Workspace 3: Animações

    private var animationsWorkspace: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                Text(L("Click any pose to preview on stage and on your desktop"))
                    .font(.system(size: 10.5))
                    .foregroundColor(.white.opacity(0.52))

                poseGroupSection(title: L("Desk & Movement"), items: movementPoses)
                poseGroupSection(title: L("Claude Code Live"), items: claudeLivePoses)
                poseGroupSection(title: L("Reactions & Focus"), items: reactionPoses)
            }
            .padding(16)
        }
    }

    private func poseGroupSection(title: String, items: [AnimationPoseItem]) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundColor(.white.opacity(0.55))
                .padding(.horizontal, 2)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(items) { item in
                    AnimationPoseTile(
                        title: item.title,
                        symbol: item.symbol,
                        selected: previewActivity == item.activity
                    ) {
                        triggerPreview(item.activity)
                    }
                }
            }
        }
    }

    // MARK: - Workspace 4: Atalhos e Gestos

    private var shortcutsWorkspace: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(L("Global shortcuts"))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(.white.opacity(0.55))
                        Spacer()
                        ShortcutResetLink(title: L("Reset defaults")) {
                            stopRecordingHotKey()
                            Preferences.resetHotKeyBindings()
                            loadHotKeyBindings()
                            onHotKeysChanged()
                        }
                    }
                    .padding(.horizontal, 2)

                    settingsGroupCard(padding: 0) {
                        VStack(spacing: 0) {
                            ForEach(Array(HotKeyAction.allCases.enumerated()), id: \.element.id) { index, action in
                                if index > 0 {
                                    settingsDivider
                                }
                                hotKeyRow(for: action)
                            }
                        }
                    }
                }

                settingsSection(title: L("Mascot gestures")) {
                    VStack(spacing: 0) {
                        gestureRow(symbol: "arrow.up.to.line",
                                   gesture: L("Drag to top edge"),
                                   effect: L("Hangs and parachute-drops after timer"))
                        settingsDivider
                        gestureRow(symbol: "display.2",
                                   gesture: L("Drag across displays"),
                                   effect: L("Moves mascot to another screen"))
                        settingsDivider
                        gestureRow(symbol: "hand.point.up.left",
                                   gesture: L("Stroke slowly with cursor"),
                                   effect: L("Pets the mascot with floating hearts"))
                        settingsDivider
                        gestureRow(symbol: "tornado",
                                   gesture: L("Shake cursor rapidly"),
                                   effect: L("Makes the mascot dizzy with stars"))
                        settingsDivider
                        gestureRow(symbol: "timer",
                                   gesture: L("Click Pomodoro bubble"),
                                   effect: L("Pauses or resumes the countdown"))
                        settingsDivider
                        gestureRow(symbol: "cursorarrow.click.2",
                                   gesture: L("Right-click mascot"),
                                   effect: L("Quick menu for actions & poses"))
                        settingsDivider
                        gestureRow(symbol: "scope",
                                   gesture: L("Annoy 3 times"),
                                   effect: L("Pulls out a laser blaster and fires at cursor!"))
                    }
                }
            }
            .padding(16)
        }
    }

    private func hotKeyRow(for action: HotKeyAction) -> some View {
        let binding = hotKeyBindings[action] ?? action.defaultBinding
        let isRecording = recordingAction == action

        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(action.title)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(.white.opacity(binding.isEnabled ? 0.92 : 0.48))
                Text(action.subtitle)
                    .font(.system(size: 10))
                    .foregroundColor(.white.opacity(binding.isEnabled ? 0.48 : 0.3))
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            HotKeyRecorderButton(
                label: isRecording ? L("Press shortcut…") : binding.displayString,
                isRecording: isRecording,
                isEnabled: binding.isEnabled
            ) {
                if isRecording {
                    stopRecordingHotKey()
                } else {
                    startRecordingHotKey(for: action)
                }
            }

            StudioToggleSwitch(isOn: Binding(
                get: { hotKeyBindings[action]?.isEnabled ?? action.defaultBinding.isEnabled },
                set: { enabled in
                    var updated = hotKeyBindings[action] ?? action.defaultBinding
                    updated.isEnabled = enabled
                    hotKeyBindings[action] = updated
                    Preferences.setHotKeyBinding(updated, for: action)
                    onHotKeysChanged()
                }
            ))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }

    private func gestureRow(symbol: String, gesture: String, effect: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.claudeOrange)
                .frame(width: 18)

            Text(gesture)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.white.opacity(0.9))

            Spacer(minLength: 8)

            Text(effect)
                .font(.system(size: 10))
                .foregroundColor(.white.opacity(0.5))
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func startRecordingHotKey(for action: HotKeyAction) {
        stopRecordingHotKey()
        recordingAction = action
        onSuspendHotKeys(true)

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Esc (53) cancela a gravação sem alterar o atalho.
            if event.keyCode == 53 {
                stopRecordingHotKey()
                return nil
            }

            let modifiers = HotKeyBinding.carbonModifiers(from: event.modifierFlags)
            let hasShortcutModifier = !event.modifierFlags.intersection([.command, .option, .control]).isEmpty
            guard hasShortcutModifier else {
                NSSound.beep()
                return nil
            }

            let newBinding = HotKeyBinding(
                keyCode: UInt32(event.keyCode),
                carbonModifiers: modifiers,
                isEnabled: true
            )

            // Evita conflito se outro atalho já usava a mesma combinação.
            for other in HotKeyAction.allCases where other != action {
                var existing = hotKeyBindings[other] ?? other.defaultBinding
                if existing.keyCode == newBinding.keyCode && existing.carbonModifiers == newBinding.carbonModifiers && existing.isEnabled {
                    existing.isEnabled = false
                    hotKeyBindings[other] = existing
                    Preferences.setHotKeyBinding(existing, for: other)
                }
            }

            hotKeyBindings[action] = newBinding
            Preferences.setHotKeyBinding(newBinding, for: action)
            stopRecordingHotKey()
            onHotKeysChanged()
            return nil
        }
    }

    private func stopRecordingHotKey() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        if recordingAction != nil {
            recordingAction = nil
            onSuspendHotKeys(false)
        }
    }

    private func loadHotKeyBindings() {
        hotKeyBindings = Dictionary(
            uniqueKeysWithValues: HotKeyAction.allCases.map { ($0, Preferences.hotKeyBinding(for: $0)) }
        )
    }

    // MARK: - Helpers de Layout Settings

    private func settingsSection<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundColor(.white.opacity(0.55))
                .padding(.horizontal, 2)

            settingsGroupCard(padding: 0, content: content)
        }
    }

    private func settingsGroupCard<Content: View>(padding: CGFloat = 11, @ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(padding)
            .background(Color.obsidianInset, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .stroke(Color.obsidianBorder, lineWidth: 0.75)
            )
    }

    private var settingsDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.06))
            .frame(height: 1)
            .padding(.leading, 12)
    }

    private func settingsToggleRow(title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(.white.opacity(0.92))
                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundColor(.white.opacity(0.48))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            StudioToggleSwitch(isOn: isOn)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }

    private func settingsPickerRow<Value: Hashable>(
        title: String,
        subtitle: String?,
        stacked: Bool = false,
        options: [(value: Value, label: String)],
        isSelected: @escaping (Value) -> Bool,
        onSelect: @escaping (Value) -> Void
    ) -> some View {
        let pickerBar = HStack(spacing: 3) {
            ForEach(options, id: \.value) { option in
                SegmentedPillOption(
                    label: option.label,
                    selected: isSelected(option.value),
                    expand: stacked
                ) {
                    onSelect(option.value)
                }
            }
        }
        .padding(3)
        .background(Color.black.opacity(0.32), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.obsidianBorder.opacity(0.75), lineWidth: 0.75)
        )

        return Group {
            if stacked {
                VStack(alignment: .leading, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.92))
                        if let subtitle {
                            Text(subtitle)
                                .font(.system(size: 10))
                                .foregroundColor(.white.opacity(0.48))
                        }
                    }
                    pickerBar
                        .frame(maxWidth: .infinity)
                }
            } else {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.92))
                        if let subtitle {
                            Text(subtitle)
                                .font(.system(size: 10))
                                .foregroundColor(.white.opacity(0.48))
                        }
                    }
                    Spacer(minLength: 8)
                    pickerBar
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }

    // MARK: - Lógica e ações

    private var activePoseTitle: String {
        switch previewActivity {
        case .idle, .walking: return L("Walk")
        case .sitting: return L("Sit")
        case .hanging: return L("Hang")
        case .parachuting: return L("Parachute")
        case .coding: return L("Code")
        case .thinking: return L("Think")
        case .asking: return L("Ask")
        case .delegating: return L("Delegate")
        case .celebrating: return L("Rocket")
        case .reading: return L("Reading")
        case .focusing: return L("Focus")
        case .sleeping: return L("Sleep")
        case .sweating: return L("Sweat")
        case .lowBattery: return L("Low battery")
        case .petting: return L("Pet")
        case .dizzy: return L("Dizzy")
        case .angry: return L("Angry")
        case .shooting: return L("Shoot")
        case .dancing: return L("Dance")
        }
    }

    private func shortDurationLabel(_ duration: TimeInterval) -> String {
        if duration <= 0 { return "∞" }
        if duration < 60 { return "\(Int(duration))s" }
        return "\(Int(duration / 60))m"
    }

    private func syncFromPreferences() {
        appearance = Preferences.mascotAppearance
        stayStill = Preferences.desktopPetStayStill
        mascotScale = Preferences.mascotScale
        walkSpeed = Preferences.mascotWalkSpeed
        sitOnActiveWindow = Preferences.mascotSitOnActiveWindow
        hangDuration = Preferences.desktopPetHangDuration
        macReactions = Preferences.mascotHardwareReactions
        sleepIdleMinutes = Preferences.mascotSleepIdleMinutes
        musicMode = Preferences.mascotMusicMode
        mascotSounds = Preferences.mascotSoundsEnabled
        focusMinutes = Preferences.pomodoroFocusMinutes
        breakMinutes = Preferences.pomodoroBreakMinutes
        distractionGuard = Preferences.distractionGuardEnabled
        distractionApps = Preferences.distractionAppsRaw
        savedLooks = Preferences.savedMascotLooks
        hooksConnected = ClaudeHooksInstaller.isInstalled
        loadHotKeyBindings()
    }

    private func saveCurrentLook() {
        let trimmed = newLookName.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = trimmed.isEmpty
            ? L("Look %d", savedLooks.count + 1)
            : trimmed
        let newLook = SavedMascotLook(name: title, appearance: appearance)
        savedLooks.insert(newLook, at: 0)
        Preferences.savedMascotLooks = savedLooks
        newLookName = ""
        isAddingLook = false
    }

    private func deleteSavedLook(_ look: SavedMascotLook) {
        savedLooks.removeAll { $0.id == look.id }
        Preferences.savedMascotLooks = savedLooks
    }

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
        case .shooting:
            onShootTest()
        case .reading:
            monitor.activity = .reading
            monitor.setStatus(action: L("Reading"),
                              detail: "DesktopPetOverlay.swift",
                              symbol: "doc.text",
                              accent: .sky)
        case .focusing, .sleeping, .sweating, .petting, .dizzy, .lowBattery, .dancing:
            onPreviewPose(activity)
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

// MARK: - Subcomponentes com estado de hover consistente

private struct StudioIconCircleButton: View {
    let symbol: String
    let helpText: String
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(.white.opacity(isHovered ? 0.96 : 0.72))
                .frame(width: 24, height: 24)
                .background(
                    (isHovered ? Color.white.opacity(0.14) : Color.obsidianSurface.opacity(0.85)),
                    in: Circle()
                )
                .overlay(Circle().stroke(isHovered ? Color.white.opacity(0.24) : Color.obsidianBorder, lineWidth: 0.75))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(helpText)
    }
}

private struct StudioSecondaryButton: View {
    let title: String
    let symbol: String
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .medium))
                Text(title)
                    .font(.system(size: 10.5, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundColor(.white.opacity(isHovered ? 0.96 : 0.78))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(
                isHovered ? Color.white.opacity(0.1) : Color.obsidianInset,
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(isHovered ? Color.white.opacity(0.22) : Color.obsidianBorder, lineWidth: 0.75)
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

private struct StudioActionButton: View {
    let title: String
    let symbol: String
    let symbolColor: Color
    let shortcut: String
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: symbol)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(symbolColor)
                Text(title)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(.white.opacity(isHovered ? 0.96 : 0.84))
                    .lineLimit(1)
                if !shortcut.isEmpty {
                    Spacer(minLength: 4)
                    Text(shortcut)
                        .font(.system(size: 9.5, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.45))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.black.opacity(0.36), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                } else {
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(
                isHovered ? Color.white.opacity(0.1) : Color.obsidianInset,
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(isHovered ? Color.white.opacity(0.22) : Color.obsidianBorder, lineWidth: 0.75)
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

private struct SectionTabButton: View {
    let title: String
    let symbol: String
    let selected: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(selected ? .claudeOrange : .white.opacity(isHovered ? 0.82 : 0.55))
                Text(title)
                    .font(.system(size: 11, weight: selected ? .semibold : .medium))
                    .foregroundColor(selected ? .white : .white.opacity(isHovered ? 0.86 : 0.6))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(
                selected ? Color.white.opacity(0.12) : (isHovered ? Color.white.opacity(0.05) : Color.clear),
                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(selected ? Color.obsidianBorder : Color.clear, lineWidth: 0.75)
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

private struct AppearanceSubTabButton: View {
    let title: String
    let countBadge: String?
    let selected: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                HStack(spacing: 4) {
                    Text(title)
                        .font(.system(size: 11, weight: selected ? .semibold : .medium))
                        .foregroundColor(selected ? .white : .white.opacity(isHovered ? 0.85 : 0.56))
                    if let countBadge {
                        Text(countBadge)
                            .font(.system(size: 9, weight: .medium, design: .rounded))
                            .foregroundColor(selected ? .claudeOrange : .white.opacity(0.4))
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 1)
                            .background(
                                (selected ? Color.claudeOrange.opacity(0.16) : Color.white.opacity(0.06)),
                                in: Capsule()
                            )
                    }
                }
                .padding(.horizontal, 8)
                .padding(.top, 2)

                Rectangle()
                    .fill(selected ? Color.claudeOrange : (isHovered ? Color.white.opacity(0.18) : Color.clear))
                    .frame(height: 2)
                    .clipShape(Capsule())
            }
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

private struct ColorSwatchButton: View {
    let color: Color
    let size: CGFloat
    let selected: Bool
    let helpText: String?
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(color)
                .frame(width: size, height: size)
                .overlay(
                    Circle()
                        .stroke(Color.white.opacity(0.18), lineWidth: 0.75)
                )
                .overlay(
                    Circle()
                        .stroke(selected ? Color.white : (isHovered ? Color.white.opacity(0.45) : Color.clear),
                                lineWidth: selected ? 2 : 1.25)
                        .padding(-3.5)
                )
                .shadow(color: color.opacity(selected ? 0.45 : 0), radius: 5, y: 1)
                .scaleEffect((isHovered && !Preferences.reduceMotion) ? 1.08 : 1.0)
                .animation(Preferences.reduceMotion ? nil : .easeOut(duration: 0.14), value: isHovered)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(helpText ?? "")
    }
}

private struct PresetChipButton: View {
    let preset: MascotPreset
    let selected: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                HStack(spacing: -4) {
                    Circle()
                        .fill(preset.appearance.bodyColor.color)
                        .frame(width: 10, height: 10)
                    Circle()
                        .fill(preset.appearance.hatColor.color)
                        .frame(width: 10, height: 10)
                        .overlay(Circle().stroke(Color.black.opacity(0.5), lineWidth: 1))
                }

                Text(preset.title)
                    .font(.system(size: 10.5, weight: selected ? .semibold : .medium))
                    .foregroundColor(selected ? .white : .white.opacity(isHovered ? 0.94 : 0.78))
                    .lineLimit(1)

                Spacer(minLength: 2)

                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.claudeOrange)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6.5)
            .background(
                selected ? Color.claudeOrange.opacity(0.15) : (isHovered ? Color.white.opacity(0.08) : Color.white.opacity(0.04)),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(selected ? Color.claudeOrange : (isHovered ? Color.white.opacity(0.22) : Color.obsidianBorder),
                            lineWidth: selected ? 1.1 : 0.75)
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

private struct WardrobeTileButton: View {
    let title: String
    let selected: Bool
    let sample: MascotAppearance
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                VStack(spacing: 5) {
                    PixelMascotSprite(
                        appearance: sample,
                        activity: .idle,
                        facingLeft: false,
                        pixel: 1.05,
                        animated: false
                    )
                    .frame(height: 30)

                    Text(title)
                        .font(.system(size: 10, weight: selected ? .semibold : .medium))
                        .foregroundColor(selected ? .white : .white.opacity(isHovered ? 0.92 : 0.72))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .padding(.horizontal, 4)

                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 10))
                        .foregroundColor(.claudeOrange)
                        .padding(4)
                }
            }
            .background(
                selected ? Color.claudeOrange.opacity(0.16) : (isHovered ? Color.white.opacity(0.08) : Color.obsidianInset),
                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(selected ? Color.claudeOrange : (isHovered ? Color.white.opacity(0.22) : Color.obsidianBorder),
                            lineWidth: selected ? 1.25 : 0.75)
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

private struct SegmentedPillOption: View {
    let label: String
    let selected: Bool
    var expand: Bool = false
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 10, weight: selected ? .semibold : .medium, design: .rounded))
                .foregroundColor(selected ? .black : .white.opacity(isHovered ? 0.94 : 0.74))
                .lineLimit(1)
                .fixedSize(horizontal: !expand, vertical: false)
                .frame(maxWidth: expand ? .infinity : nil)
                .padding(.horizontal, expand ? 4 : 8)
                .padding(.vertical, 4)
                .background(
                    selected ? Color.claudeOrange : (isHovered ? Color.white.opacity(0.08) : Color.clear),
                    in: RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

private struct StudioToggleSwitch: View {
    @Binding var isOn: Bool
    @State private var isHovered = false

    var body: some View {
        Button {
            if Preferences.reduceMotion {
                isOn.toggle()
            } else {
                withAnimation(.easeOut(duration: 0.16)) {
                    isOn.toggle()
                }
            }
        } label: {
            ZStack {
                Capsule()
                    .fill(isOn ? Color.claudeOrange : Color.white.opacity(isHovered ? 0.22 : 0.15))
                    .overlay(
                        Capsule().stroke(isOn ? Color.clear : Color.obsidianBorder, lineWidth: 0.75)
                    )
                Circle()
                    .fill(Color.white)
                    .frame(width: 15, height: 15)
                    .shadow(color: Color.black.opacity(0.32), radius: 1.5, y: 1)
                    .offset(x: isOn ? 7.5 : -7.5)
            }
            .frame(width: 34, height: 19)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

private struct PomodoroControlRow: View {
    @ObservedObject var pomodoro: PomodoroManager
    let focusMinutes: Int
    let breakMinutes: Int
    let onEnsurePetVisible: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            if pomodoro.isActive {
                Circle()
                    .fill(pomodoro.phase == .focus ? Color.claudeOrange : Color.antigravityMint)
                    .frame(width: 7, height: 7)

                VStack(alignment: .leading, spacing: 1.5) {
                    HStack(spacing: 5) {
                        Text(pomodoro.phase == .focus ? L("Focus") : L("Break"))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white)
                        if pomodoro.isPaused {
                            Text("· \(L("Paused"))")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(.memoryAmber)
                        }
                    }
                    Text(pomodoro.formattedRemaining)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(pomodoro.phase == .focus ? .claudeOrange : .antigravityMint)
                }

                Spacer(minLength: 8)

                PomodoroPillButton(
                    title: pomodoro.isPaused ? L("Resume") : L("Pause"),
                    symbol: pomodoro.isPaused ? "play.fill" : "pause.fill",
                    prominent: false
                ) {
                    pomodoro.togglePause()
                }

                PomodoroPillButton(
                    title: L("Stop"),
                    symbol: "stop.fill",
                    prominent: false
                ) {
                    pomodoro.stop()
                }
            } else {
                Circle()
                    .fill(Color.white.opacity(0.32))
                    .frame(width: 7, height: 7)

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(L("Ready to focus"))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.92))
                    Text(String(format: "%02d:00", focusMinutes))
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(.white.opacity(0.45))
                }

                Spacer(minLength: 8)

                PomodoroPillButton(
                    title: L("Start focus"),
                    symbol: "play.fill",
                    prominent: true
                ) {
                    pomodoro.startFocus(minutes: focusMinutes)
                    onEnsurePetVisible()
                }

                PomodoroPillButton(
                    title: L("Start break"),
                    symbol: "cup.and.saucer",
                    prominent: false
                ) {
                    pomodoro.startBreak(minutes: breakMinutes)
                    onEnsurePetVisible()
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }
}

private struct PomodoroPillButton: View {
    let title: String
    let symbol: String
    let prominent: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4.5) {
                Image(systemName: symbol)
                    .font(.system(size: 9.5, weight: .semibold))
                Text(title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundColor(prominent ? .black : .white.opacity(isHovered ? 0.96 : 0.84))
            .padding(.horizontal, 10)
            .padding(.vertical, 5.5)
            .background(
                prominent
                    ? (isHovered ? Color.claudeOrange.opacity(0.88) : Color.claudeOrange)
                    : (isHovered ? Color.white.opacity(0.14) : Color.white.opacity(0.08)),
                in: Capsule()
            )
            .overlay(
                Capsule().stroke(prominent ? Color.clear : Color.obsidianBorder, lineWidth: 0.75)
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

private struct HooksActionButton: View {
    let connected: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Text(connected ? L("Disconnect") : L("Connect"))
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundColor(connected ? .white.opacity(isHovered ? 0.98 : 0.85) : .black)
                .padding(.horizontal, 11)
                .padding(.vertical, 5.5)
                .background(
                    connected ? (isHovered ? Color.white.opacity(0.16) : Color.white.opacity(0.1))
                              : (isHovered ? Color.antigravityMint.opacity(0.88) : Color.antigravityMint),
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

private struct AnimationPoseTile: View {
    let title: String
    let symbol: String
    let selected: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(selected ? .claudeOrange : .white.opacity(isHovered ? 0.9 : 0.62))
                    .frame(width: 14)

                Text(title)
                    .font(.system(size: 10.5, weight: selected ? .semibold : .medium))
                    .foregroundColor(selected ? .white : .white.opacity(isHovered ? 0.94 : 0.78))
                    .lineLimit(1)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7.5)
            .background(
                selected ? Color.claudeOrange.opacity(0.16) : (isHovered ? Color.white.opacity(0.08) : Color.obsidianInset),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(selected ? Color.claudeOrange : (isHovered ? Color.white.opacity(0.22) : Color.obsidianBorder),
                            lineWidth: selected ? 1.1 : 0.75)
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

private struct HotKeyRecorderButton: View {
    let label: String
    let isRecording: Bool
    let isEnabled: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .foregroundColor(isRecording ? .claudeOrange : .white.opacity(isEnabled ? (isHovered ? 0.96 : 0.84) : 0.38))
                .lineLimit(1)
                .padding(.horizontal, 9)
                .padding(.vertical, 4.5)
                .background(
                    isRecording
                        ? Color.claudeOrange.opacity(0.14)
                        : (isHovered ? Color.white.opacity(0.11) : Color.black.opacity(0.35)),
                    in: RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                        .stroke(
                            isRecording
                                ? Color.claudeOrange
                                : (isHovered ? Color.white.opacity(0.24) : Color.obsidianBorder),
                            lineWidth: isRecording ? 1.1 : 0.75
                        )
                )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

private struct ShortcutResetLink: View {
    let title: String
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(isHovered ? .claudeOrange : .white.opacity(0.55))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

private struct LevelProgressPill: View {
    @ObservedObject var progress: MascotProgressStore

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(L("Lv. %d · %@", progress.level, progress.rankTitle))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.white.opacity(0.9))
                    .lineLimit(1)

                Spacer(minLength: 4)

                if progress.snapshot.currentStreakDays > 0 {
                    HStack(spacing: 3) {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 9))
                            .foregroundColor(.memoryAmber)
                        Text("\(progress.snapshot.currentStreakDays)d")
                            .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                            .foregroundColor(.memoryAmber)
                    }
                }

                Text("\(progress.snapshot.totalXP) XP")
                    .font(.system(size: 9.5, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(.white.opacity(0.5))
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.08))
                    Capsule()
                        .fill(Color.claudeOrange)
                        .frame(width: max(6, geo.size.width * progress.levelProgress))
                }
            }
            .frame(height: 4)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.obsidianInset, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.obsidianBorder, lineWidth: 0.75)
        )
    }
}

private struct ProgressStreakCard: View {
    @ObservedObject var progress: MascotProgressStore

    var body: some View {
        let days = progress.last7Days
        let maxCount = max(1, days.map(\.count).max() ?? 1)

        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 10) {
                statPill(title: L("Pomodoros"),
                         value: "\(progress.snapshot.pomodorosCompleted)",
                         color: .claudeOrange)
                statPill(title: L("Reminders done"),
                         value: "\(progress.snapshot.remindersCompleted)",
                         color: .antigravityMint)
                statPill(title: L("Streak"),
                         value: "\(progress.snapshot.currentStreakDays)d",
                         color: .memoryAmber)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(L("Last 7 days focus"))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.white.opacity(0.55))
                    Spacer()
                    Text("\(progress.snapshot.totalXP) / \(progress.nextLevelXP) XP")
                        .font(.system(size: 9.5, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(.white.opacity(0.45))
                }

                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(days) { day in
                        VStack(spacing: 3) {
                            Spacer(minLength: 0)
                            let fraction = CGFloat(day.count) / CGFloat(maxCount)
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(day.count > 0
                                      ? (day.isToday ? Color.claudeOrange : Color.claudeOrange.opacity(0.55))
                                      : Color.white.opacity(0.08))
                                .frame(height: day.count > 0 ? max(8, 28 * fraction) : 4)
                            Text(day.label)
                                .font(.system(size: 9, weight: day.isToday ? .bold : .medium, design: .rounded))
                                .foregroundColor(day.isToday ? .white.opacity(0.88) : .white.opacity(0.42))
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 44)
            }
        }
        .padding(12)
    }

    private func statPill(title: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(color)
            Text(title)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundColor(.white.opacity(0.55))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.obsidianBorder.opacity(0.7), lineWidth: 0.75)
        )
    }
}

private struct SavedLookChipButton: View {
    let look: SavedMascotLook
    let selected: Bool
    let onSelect: () -> Void
    let onDelete: () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onSelect) {
                HStack(spacing: 7) {
                    HStack(spacing: -4) {
                        Circle()
                            .fill(look.appearance.bodyColor.color)
                            .frame(width: 10, height: 10)
                        Circle()
                            .fill(look.appearance.hatColor.color)
                            .frame(width: 10, height: 10)
                            .overlay(Circle().stroke(Color.black.opacity(0.5), lineWidth: 1))
                    }

                    Text(look.name)
                        .font(.system(size: 10.5, weight: selected ? .semibold : .medium))
                        .foregroundColor(selected ? .white : .white.opacity(isHovered ? 0.94 : 0.78))
                        .lineLimit(1)

                    Spacer(minLength: 2)
                }
            }
            .buttonStyle(.plain)

            if isHovered {
                Button(action: onDelete) {
                    Image(systemName: "trash")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.48))
                }
                .buttonStyle(.plain)
                .help(L("Delete look"))
            } else if selected {
                Image(systemName: "checkmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.claudeOrange)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6.5)
        .background(
            selected ? Color.claudeOrange.opacity(0.15) : (isHovered ? Color.white.opacity(0.08) : Color.white.opacity(0.04)),
            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(selected ? Color.claudeOrange : (isHovered ? Color.white.opacity(0.22) : Color.obsidianBorder),
                        lineWidth: selected ? 1.1 : 0.75)
        )
        .onHover { isHovered = $0 }
    }
}
