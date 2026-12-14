import AppKit
import Combine
import QuartzCore
import SwiftUI

/// Mascote do Claude caminhando na base da tela, reagindo aos eventos do
/// Claude Code (codando com café + laptop, pensando, delegando com varinha +
/// subagentes de paraquedas, comemorando com foguete e abrindo popup/bubble
/// rico quando trabalha ou faz alguma pergunta). Suporta arraste interativo
/// entre múltiplos monitores.
@MainActor
final class DesktopPetOverlay {
    static let compactSize = NSSize(width: 132, height: 112)
    static let statusSize = NSSize(width: 248, height: 160)
    static let popupSize = NSSize(width: 300, height: 238)
    static let subagentSize = NSSize(width: 100, height: 108)
    private enum PhysicsCadence {
        case active
        case windowTrack
        case idle

        var interval: TimeInterval {
            switch self {
            case .active: return 1.0 / 24.0
            case .windowTrack: return 1.0
            case .idle: return 0.50
            }
        }

        var tolerance: TimeInterval {
            switch self {
            case .active: return 0.008
            case .windowTrack: return 0.20
            case .idle: return 0.15
            }
        }
    }

    private static let walkSpeed: CGFloat = 42
    private static let parachuteSpeed: CGFloat = 78
    private static let countdownThreshold: TimeInterval = 5.0
    private static let hoverDelay: TimeInterval = 0.12
    private static let hoverCloseDelay: TimeInterval = 0.22
    private static let dockSitDuration: TimeInterval = 120
    private static let dockSitCooldown: TimeInterval = 75
    private static let jumpDuration: TimeInterval = 0.44
    private static let angryDuration: TimeInterval = 4.6
    private static let shootingDuration: TimeInterval = 5.0
    private static let annoyWindow: TimeInterval = 45.0
    private static let fireInterval: TimeInterval = 0.20

    private struct LaserBolt {
        let id = UUID()
        let panel: NSPanel
        var x: CGFloat
        var y: CGFloat
        let vx: CGFloat
        let vy: CGFloat
        var life: TimeInterval
        let maxLife: TimeInterval
    }

    private let monitor: ClaudeActivityMonitor
    private let reminders: MascotReminderStore
    private let memory: MemoryMonitor
    private let pomodoro: PomodoroManager
    private let music: MusicPlaybackMonitor
    private let dockAnchorProvider: () -> SideDockAnchor?
    private let onOpenCustomizer: () -> Void
    private let onOpenReminders: () -> Void
    private let onQuickReminder: () -> Void
    private let onToggleHooks: () -> Void
    private let onHidePet: () -> Void

    private let state = DesktopPetState()
    private var panel: NSPanel?
    private var physicsTimer: Timer?
    private var physicsCadence: PhysicsCadence?
    private var lastPhysicsTimestamp: TimeInterval = CACurrentMediaTime()
    private var lastIdleMouseCheck: TimeInterval = 0
    private var lastIdleTimeCheck: TimeInterval = 0
    private var cachedSystemIdleSleeping = false
    private var screenObserver: NSObjectProtocol?
    private var mouseMonitors: [Any] = []
    private var hoverOpenWork: DispatchWorkItem?
    private var hoverCloseWork: DispatchWorkItem?
    private var recentCursorPoints: [(date: Date, x: CGFloat)] = []
    private var lastPetFeedback = Date.distantPast
    private var cancellables: Set<AnyCancellable> = []

    // Estado físico do mascote principal e tela ativa
    private var currentScreen: NSScreen?
    private var mascotCenterX: CGFloat = 260
    private var mascotBaseY: CGFloat = 60
    private var direction: CGFloat = 1
    private var isPausedOnWalk = false
    private var nextWalkToggle = Date().addingTimeInterval(6)
    private var isParachuting = false
    private var parachutePhase: Double = 0
    private var isHanging = false
    private var hangReleaseDate: Date?
    private var isSittingOnDock = false
    private var sitUntil: Date?
    private var seatedDockRect: NSRect?
    private var seatedDockEdge: SideDockEdge?
    private var nextDockSitAllowed = Date().addingTimeInterval(6)
    private var jumpState: (startX: CGFloat, startY: CGFloat, endX: CGFloat, endY: CGFloat, elapsed: TimeInterval, targetAnchor: SideDockAnchor)?
    private var isFallingAngry = false
    private var fallVelocity: CGFloat = 0
    private var angryUntil: Date?
    private var draggedOffDock = false
    private var dizzyUntil: Date?
    private var pettingUntil: Date?
    private var reactionTestUntil: Date?
    private var reactionTestActivity: MascotActivity?
    private var celebrationUntil: Date?
    private var isDragging = false
    private var annoyTimestamps: [Date] = []
    private var shootingUntil: Date?
    private var nextShotAt: Date = .distantPast
    private var shotCounter = 0
    private var activeBolts: [LaserBolt] = []
    private var isSittingOnWindow = false
    private var seatedWindowID: CGWindowID?
    private var seatedWindowPID: pid_t = 0
    private var windowSitUntil: Date?
    private var nextWindowSitAllowed = Date().addingTimeInterval(2.5)
    private var nextWindowCheckAt = Date.distantPast
    private var windowJumpState: (startX: CGFloat, startY: CGFloat, endX: CGFloat, endY: CGFloat, elapsed: TimeInterval, target: ActiveWindowTracker.WindowTarget)?
    private nonisolated(unsafe) var workspaceAppObserver: NSObjectProtocol?

    // Pool de janelinhas para mini-robôs subagentes
    private var subagentWindows: [String: SubagentWindowEntry] = [:]

    init(monitor: ClaudeActivityMonitor,
         reminders: MascotReminderStore,
         memory: MemoryMonitor,
         pomodoro: PomodoroManager,
         music: MusicPlaybackMonitor,
         dockAnchorProvider: @escaping () -> SideDockAnchor?,
         onOpenCustomizer: @escaping () -> Void,
         onOpenReminders: @escaping () -> Void,
         onQuickReminder: @escaping () -> Void,
         onToggleHooks: @escaping () -> Void,
         onHidePet: @escaping () -> Void) {
        self.monitor = monitor
        self.reminders = reminders
        self.memory = memory
        self.pomodoro = pomodoro
        self.music = music
        self.dockAnchorProvider = dockAnchorProvider
        self.onOpenCustomizer = onOpenCustomizer
        self.onOpenReminders = onOpenReminders
        self.onQuickReminder = onQuickReminder
        self.onToggleHooks = onToggleHooks
        self.onHidePet = onHidePet

        state.appearance = Preferences.mascotAppearance
        state.scale = Preferences.mascotScale

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.apply() }
        }

        monitor.$activity
            .receive(on: RunLoop.main)
            .sink { [weak self] newActivity in
                self?.handleActivityChange(newActivity)
            }
            .store(in: &cancellables)

        monitor.$statusInfo
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.syncPanelFrame()
            }
            .store(in: &cancellables)

        monitor.$activePopup
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.syncPanelFrame()
            }
            .store(in: &cancellables)

        monitor.$subagents
            .receive(on: RunLoop.main)
            .sink { [weak self] agents in
                self?.syncSubagents(agents)
            }
            .store(in: &cancellables)

        reminders.$activePrompt
            .receive(on: RunLoop.main)
            .sink { [weak self] prompt in
                self?.handleReminderPromptChange(prompt)
            }
            .store(in: &cancellables)

        reminders.$reminders
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, self.state.isHoveringTasks, self.reminders.pendingReminders.isEmpty else { return }
                self.cancelHoverNow()
            }
            .store(in: &cancellables)

        pomodoro.$phase
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.syncPanelFrame()
            }
            .store(in: &cancellables)

        music.$isPlaying
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.syncPanelFrame()
            }
            .store(in: &cancellables)

        workspaceAppObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.isSittingOnWindow, Preferences.mascotSitOnActiveWindow else { return }
                self.nextWindowCheckAt = .distantPast
                self.stepPhysics()
            }
        }
    }

    deinit {
        if let workspaceAppObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(workspaceAppObserver)
        }
    }

    // MARK: Ciclo de vida

    func apply() {
        guard Preferences.showDesktopPet, let screen = targetScreen else {
            cancelHoverNow()
            celebrationUntil = nil
            shootingUntil = nil
            clearBolts()
            stopPhysics()
            stopMouseMonitors()
            panel?.orderOut(nil)
            clearSubagentWindows()
            return
        }

        currentScreen = screen
        state.appearance = Preferences.mascotAppearance
        state.scale = Preferences.mascotScale
        let visible = screen.visibleFrame
        let minX = visible.minX + 64
        let maxX = max(minX, visible.maxX - 64)
        if mascotCenterX < minX || mascotCenterX > maxX {
            mascotCenterX = minX + (maxX - minX) * 0.35
        }
        if !isParachuting && !isDragging && !isHanging && !isSittingOnDock && !isFallingAngry && jumpState == nil {
            mascotBaseY = baselineY(on: screen)
        }

        panel = panel ?? makePanel()
        panel?.level = (isHanging || isSittingOnDock) ? .statusBar : .floating
        syncPanelFrame()
        panel?.orderFrontRegardless()
        startPhysics()
        watchMouse()
    }

    func refreshAppearance() {
        state.appearance = Preferences.mascotAppearance
        state.scale = Preferences.mascotScale
        if isSittingOnWindow && !Preferences.mascotSitOnActiveWindow, let screen = currentScreen ?? targetScreen {
            dropFromWindowToFloor(floorY: baselineY(on: screen))
            return
        }
        syncPanelFrame()
    }

    func syncStayStillPreference() {
        guard !isHanging && !isParachuting && !isDragging else { return }
        if Preferences.desktopPetStayStill {
            if monitor.activity == .walking {
                state.overrideActivity = .idle
            }
        } else if state.overrideActivity == .idle {
            state.overrideActivity = nil
        }
        ensureActivePhysicsIfNeeded()
    }

    func toggleStayStill() {
        Preferences.desktopPetStayStill.toggle()
        syncStayStillPreference()
    }

    func updateHangDuration(_ duration: TimeInterval) {
        Preferences.desktopPetHangDuration = duration
        guard isHanging else { return }
        hangReleaseDate = duration > 0 ? Date().addingTimeInterval(duration) : nil
        if state.hangCountdown != nil {
            state.hangCountdown = nil
            syncPanelFrame()
        }
    }

    func hangAtTop(on screen: NSScreen? = nil, centerX: CGFloat? = nil, countdownNow: Bool = false) {
        guard Preferences.showDesktopPet, let target = screen ?? targetScreen else { return }
        cancelHoverNow()
        celebrationUntil = nil
        clearDockSitAndAngry()
        currentScreen = target
        Preferences.desktopPetScreenName = target.localizedName

        let visible = target.visibleFrame
        let minX = visible.minX + 64
        let maxX = max(minX, visible.maxX - 64)
        mascotCenterX = max(minX, min(centerX ?? mascotCenterX, maxX))

        isParachuting = false
        isHanging = true
        state.isHanging = true
        state.overrideActivity = .hanging
        state.hangCountdown = nil

        if countdownNow {
            hangReleaseDate = Date().addingTimeInterval(Self.countdownThreshold + 0.15)
        } else {
            let duration = Preferences.desktopPetHangDuration
            hangReleaseDate = duration > 0 ? Date().addingTimeInterval(duration) : nil
        }

        panel = panel ?? makePanel()
        panel?.level = .statusBar
        syncPanelFrame()
        panel?.orderFrontRegardless()
        startPhysics()
    }

    func releaseFromTopWithParachute() {
        guard isHanging, let screen = targetScreen else { return }
        cancelHoverNow()
        celebrationUntil = nil
        clearDockSitAndAngry()
        isHanging = false
        state.isHanging = false
        hangReleaseDate = nil
        state.hangCountdown = nil

        mascotBaseY = max(baselineY(on: screen) + 120, screen.frame.maxY - 72)
        panel?.level = .floating
        isParachuting = true
        parachutePhase = 0
        state.overrideActivity = .parachuting
        syncPanelFrame()
        ensureActivePhysicsIfNeeded()
    }

    func triggerParachuteDrop() {
        guard Preferences.showDesktopPet, let screen = targetScreen else { return }
        cancelHoverNow()
        celebrationUntil = nil
        clearDockSitAndAngry()
        isHanging = false
        state.isHanging = false
        hangReleaseDate = nil
        state.hangCountdown = nil
        panel?.level = .floating
        mascotBaseY = baselineY(on: screen) + 220
        isParachuting = true
        parachutePhase = 0
        state.overrideActivity = .parachuting
        syncPanelFrame()
        ensureActivePhysicsIfNeeded()
    }

    /// Envia o mascote (e eventuais subagentes) para outro monitor com pouso de paraquedas.
    func moveToScreen(_ destination: NSScreen) {
        cancelHoverNow()
        celebrationUntil = nil
        clearDockSitAndAngry()
        let oldWidth = max(1, (currentScreen ?? destination).visibleFrame.width)
        let oldMinX = (currentScreen ?? destination).visibleFrame.minX
        let relativeX = min(max((mascotCenterX - oldMinX) / oldWidth, 0.12), 0.88)

        currentScreen = destination
        Preferences.desktopPetScreenName = destination.localizedName

        isHanging = false
        state.isHanging = false
        hangReleaseDate = nil
        state.hangCountdown = nil
        panel?.level = .floating

        let visible = destination.visibleFrame
        mascotCenterX = visible.minX + relativeX * visible.width
        mascotBaseY = baselineY(on: destination) + 190
        isParachuting = true
        parachutePhase = 0
        state.overrideActivity = .parachuting
        syncPanelFrame()
        repositionSubagents(on: destination)
        ensureActivePhysicsIfNeeded()
    }

    private var targetScreen: NSScreen? {
        if let current = currentScreen, NSScreen.screens.contains(current) {
            return current
        }
        if let savedName = Preferences.desktopPetScreenName,
           let matched = NSScreen.screens.first(where: { $0.localizedName == savedName }) {
            return matched
        }
        return NSScreen.main ?? NSScreen.screens.first
    }

    private func baselineY(on screen: NSScreen) -> CGFloat {
        screen.visibleFrame.minY + 4
    }

    private func handleActivityChange(_ newActivity: MascotActivity) {
        if isParachuting || isHanging { return }
        if reminders.activePrompt != nil { return }
        state.overrideActivity = (newActivity == .walking && Preferences.desktopPetStayStill) ? .idle : nil
        if newActivity == .asking {
            if let screen = targetScreen {
                state.facingLeft = mascotCenterX > screen.frame.midX
            }
        }
        ensureActivePhysicsIfNeeded()
    }

    private func handleReminderPromptChange(_ prompt: MascotReminder?) {
        if prompt != nil {
            cancelHoverNow()
            if !isHanging && !isParachuting {
                if let screen = targetScreen {
                    state.facingLeft = mascotCenterX > screen.frame.midX
                }
                state.overrideActivity = .asking
            }
        } else if state.overrideActivity == .asking && monitor.activePopup == nil {
            state.overrideActivity = (monitor.activity == .walking && Preferences.desktopPetStayStill) ? .idle : nil
        }
        syncPanelFrame()
    }

    func playCelebrationBurst() {
        guard !isHanging && !isParachuting && !isSittingOnDock && !isFallingAngry else { return }
        cancelHoverNow()
        celebrationUntil = Date().addingTimeInterval(1.8)
        state.overrideActivity = .celebrating
    }

    // MARK: Interação física com o Dock de Status (sentar 2min & cair bravo)

    private func seatPoint(for anchor: SideDockAnchor, preferredX: CGFloat) -> (x: CGFloat, baseY: CGFloat, facingLeft: Bool)? {
        let rect = anchor.railRect
        switch anchor.edge {
        case .bottom:
            let minSeatX = rect.minX + 28
            let maxSeatX = max(minSeatX, rect.maxX - 28)
            let clampedX = min(max(preferredX, minSeatX), maxSeatX)
            return (clampedX, rect.maxY - 15, state.facingLeft)
        case .right:
            let ledgeY = rect.maxY - SideDockOverlay.flare + 2
            return (rect.minX + 24, ledgeY - 15, true)
        case .left:
            let ledgeY = rect.maxY - SideDockOverlay.flare + 2
            return (rect.maxX - 24, ledgeY - 15, false)
        case .top:
            return nil
        }
    }

    func sitOnDock(animated: Bool = true) {
        guard Preferences.showDesktopPet,
              let anchor = dockAnchorProvider(),
              let seat = seatPoint(for: anchor, preferredX: mascotCenterX) else {
            return
        }
        cancelHoverNow()
        celebrationUntil = nil
        angryUntil = nil
        state.angryMessage = nil
        isHanging = false
        state.isHanging = false
        hangReleaseDate = nil
        state.hangCountdown = nil
        isParachuting = false
        isFallingAngry = false

        let sameScreen = anchor.screen == currentScreen
        currentScreen = anchor.screen
        Preferences.desktopPetScreenName = anchor.screen.localizedName
        panel = panel ?? makePanel()

        if animated && sameScreen {
            MascotSoundEffect.play(.jump)
            jumpState = (
                startX: mascotCenterX,
                startY: mascotBaseY,
                endX: seat.x,
                endY: seat.baseY,
                elapsed: 0,
                targetAnchor: anchor
            )
            state.facingLeft = seat.x < mascotCenterX
            state.overrideActivity = .celebrating
            panel?.level = .statusBar
            panel?.orderFrontRegardless()
            startPhysics()
        } else {
            seatImmediately(on: anchor, seat: seat)
        }
    }

    private func seatImmediately(on anchor: SideDockAnchor, seat: (x: CGFloat, baseY: CGFloat, facingLeft: Bool)) {
        jumpState = nil
        mascotCenterX = seat.x
        mascotBaseY = seat.baseY
        isSittingOnDock = true
        sitUntil = Date().addingTimeInterval(Self.dockSitDuration)
        seatedDockRect = anchor.railRect
        seatedDockEdge = anchor.edge
        state.facingLeft = seat.facingLeft
        state.overrideActivity = .sitting
        panel?.level = .statusBar
        syncPanelFrame()
        panel?.orderFrontRegardless()
        startPhysics()
    }

    func handleDockAnchorChanged(_ newAnchor: SideDockAnchor?) {
        if let jump = jumpState {
            guard let newAnchor,
                  newAnchor.screen == jump.targetAnchor.screen,
                  newAnchor.edge == jump.targetAnchor.edge else {
                jumpState = nil
                knockOffDock()
                return
            }
        }
        guard isSittingOnDock else { return }
        guard let newAnchor,
              newAnchor.screen == currentScreen,
              newAnchor.edge == seatedDockEdge,
              let seated = seatedDockRect,
              hypot(newAnchor.railRect.minX - seated.minX, newAnchor.railRect.minY - seated.minY) <= 10 else {
            knockOffDock()
            return
        }
        seatedDockRect = newAnchor.railRect
    }

    func knockOffDock() {
        cancelHoverNow()
        celebrationUntil = nil
        jumpState = nil
        isSittingOnDock = false
        sitUntil = nil
        seatedDockRect = nil
        seatedDockEdge = nil
        isParachuting = false
        isHanging = false
        state.isHanging = false
        hangReleaseDate = nil
        state.hangCountdown = nil

        panel?.level = .floating
        isFallingAngry = true
        fallVelocity = 0
        state.overrideActivity = .angry
        syncPanelFrame()
        startPhysics()
    }

    func triggerAngryReaction(duration: TimeInterval = 4.6,
                              customMessage: String? = nil,
                              trackAnnoyance: Bool = true) {
        if trackAnnoyance && registerAnnoyance() {
            return
        }
        cancelHoverNow()
        celebrationUntil = nil
        clearDockSitAndAngry()
        MascotSoundEffect.play(.angry)
        angryUntil = Date().addingTimeInterval(duration)
        state.overrideActivity = .angry
        let lines = [
            L("Hey!! I was sitting there! 😤"),
            L("Seriously?! You knocked me off! 💢"),
            L("Can't even rest in peace… 😠")
        ]
        state.angryMessage = customMessage ?? lines.randomElement()
        nextDockSitAllowed = Date().addingTimeInterval(45)
        syncPanelFrame()
    }

    func triggerShootingRampage(duration: TimeInterval = 5.0) {
        cancelHoverNow()
        celebrationUntil = nil
        clearDockSitAndAngry()
        isHanging = false
        state.isHanging = false
        hangReleaseDate = nil
        state.hangCountdown = nil
        panel?.level = .floating
        if let screen = targetScreen {
            let floorY = baselineY(on: screen)
            if mascotBaseY < floorY { mascotBaseY = floorY }
        }
        shootingUntil = Date().addingTimeInterval(duration)
        nextShotAt = .distantPast
        shotCounter = 0
        state.overrideActivity = .shooting
        let lines = [
            L("ENOUGH!! PEW PEW PEW!! 🔫🔥"),
            L("You asked for it!! Laser time!! ⚡💢")
        ]
        state.angryMessage = lines.randomElement()
        MascotSoundEffect.play(.angry)
        syncPanelFrame()
        startPhysics()
    }

    @discardableResult
    private func registerAnnoyance() -> Bool {
        let now = Date()
        annoyTimestamps = annoyTimestamps.filter { now.timeIntervalSince($0) <= Self.annoyWindow }
        annoyTimestamps.append(now)
        if annoyTimestamps.count >= 3 {
            annoyTimestamps.removeAll()
            triggerShootingRampage()
            return true
        }
        return false
    }

    func previewPose(_ activity: MascotActivity, duration: TimeInterval = 3.5) {
        cancelHoverNow()
        reactionTestActivity = activity
        reactionTestUntil = Date().addingTimeInterval(duration)
        state.overrideActivity = activity
        syncPanelFrame()
    }

    func triggerDistractionWarning(appName: String) {
        cancelHoverNow()
        celebrationUntil = nil
        clearDockSitAndAngry()
        state.angryMessage = L("Hey! Back to focus! (%@) 🎯", appName)
        MascotSoundEffect.play(.angry)
        if Preferences.reduceMotion {
            angryUntil = Date().addingTimeInterval(3.5)
            state.overrideActivity = .angry
            syncPanelFrame()
        } else {
            shootingUntil = Date().addingTimeInterval(1.4)
            nextShotAt = .distantPast
            shotCounter = 0
            state.overrideActivity = .shooting
            syncPanelFrame()
            startPhysics()
        }
    }

    private func windowSeatPosition(
        for target: ActiveWindowTracker.WindowTarget,
        preferredX: CGFloat? = nil
    ) -> (x: CGFloat, baseY: CGFloat, useStatusBarLevel: Bool) {
        let minWindowX = target.frame.minX + 52
        let maxWindowX = max(minWindowX, target.frame.maxX - 52)
        let defaultX = target.frame.minX + target.frame.width * 0.72
        let x = min(max(preferredX ?? defaultX, minWindowX), maxWindowX)

        let spriteH = state.scale.frameHeight
        let idealY = target.frame.maxY - round(10 * state.scale.multiplier)
        let maxSafeY = target.screen.frame.maxY - spriteH - 2
        let baseY = min(idealY, maxSafeY)
        let useStatusBarLevel = (baseY + spriteH > target.screen.visibleFrame.maxY - 4)
        return (x, baseY, useStatusBarLevel)
    }

    func sitOnActiveWindow(
        animated: Bool = true,
        target overrideTarget: ActiveWindowTracker.WindowTarget? = nil,
        preferredX: CGFloat? = nil
    ) {
        guard Preferences.showDesktopPet else { return }
        guard let target = overrideTarget ?? ActiveWindowTracker.frontmostWindow(preferredScreen: currentScreen) else { return }
        cancelHoverNow()
        celebrationUntil = nil
        clearDockSitAndAngry()
        isHanging = false
        state.isHanging = false
        hangReleaseDate = nil
        state.hangCountdown = nil

        let seat = windowSeatPosition(for: target, preferredX: preferredX)
        let sameScreen = (target.screen == currentScreen) && panel != nil
        currentScreen = target.screen
        Preferences.desktopPetScreenName = target.screen.localizedName
        panel = panel ?? makePanel()

        if animated && sameScreen && !Preferences.reduceMotion {
            MascotSoundEffect.play(.jump)
            windowJumpState = (
                startX: mascotCenterX,
                startY: mascotBaseY,
                endX: seat.x,
                endY: seat.baseY,
                elapsed: 0,
                target: target
            )
            state.facingLeft = seat.x < mascotCenterX
            state.overrideActivity = .celebrating
            panel?.level = seat.useStatusBarLevel ? .statusBar : .floating
            panel?.orderFrontRegardless()
            startPhysics()
        } else {
            seatImmediatelyOnWindow(target: target, seat: seat)
        }
    }

    private func seatImmediatelyOnWindow(
        target: ActiveWindowTracker.WindowTarget,
        seat: (x: CGFloat, baseY: CGFloat, useStatusBarLevel: Bool)
    ) {
        windowJumpState = nil
        mascotCenterX = seat.x
        mascotBaseY = seat.baseY
        isSittingOnWindow = true
        seatedWindowID = target.windowID
        seatedWindowPID = target.pid
        windowSitUntil = Preferences.mascotSitOnActiveWindow ? nil : Date().addingTimeInterval(90)
        nextWindowCheckAt = Date().addingTimeInterval(1.0)
        state.overrideActivity = .sitting
        panel?.level = seat.useStatusBarLevel ? .statusBar : .floating
        syncPanelFrame()
        panel?.orderFrontRegardless()
        startPhysics()
    }

    private func clearDockSitAndAngry() {
        isSittingOnDock = false
        sitUntil = nil
        seatedDockRect = nil
        seatedDockEdge = nil
        isSittingOnWindow = false
        seatedWindowID = nil
        seatedWindowPID = 0
        windowSitUntil = nil
        jumpState = nil
        windowJumpState = nil
        isFallingAngry = false
        fallVelocity = 0
        angryUntil = nil
        shootingUntil = nil
        dizzyUntil = nil
        pettingUntil = nil
        reactionTestUntil = nil
        reactionTestActivity = nil
        draggedOffDock = false
        state.angryMessage = nil
    }

    private func clearBolts() {
        for bolt in activeBolts {
            bolt.panel.orderOut(nil)
            bolt.panel.close()
        }
        activeBolts.removeAll()
    }

    // MARK: Hover sobre o mascote para listar tarefas em aberto

    private func watchMouse() {
        guard mouseMonitors.isEmpty else { return }
        let handler: (NSEvent) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.handleMouseMoved() }
        }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved, handler: handler) {
            mouseMonitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved, handler: { event in
            handler(event)
            return event
        }) {
            mouseMonitors.append(local)
        }
    }

    private func stopMouseMonitors() {
        for monitor in mouseMonitors {
            NSEvent.removeMonitor(monitor)
        }
        mouseMonitors.removeAll()
    }

    private func spriteHitRect() -> NSRect {
        guard let panel else { return .zero }
        if isHanging {
            return NSRect(x: mascotCenterX - 44, y: panel.frame.maxY - 62, width: 88, height: 66)
        }
        return NSRect(x: mascotCenterX - 44, y: mascotBaseY, width: 88, height: 72)
    }

    private func handleMouseMoved() {
        guard panel?.isVisible == true, !isDragging, !isParachuting else { return }
        let point = NSEvent.mouseLocation
        let inSprite = spriteHitRect().contains(point)

        if !inSprite && !state.isHoveringTasks {
            let nowMedia = CACurrentMediaTime()
            if nowMedia - lastIdleMouseCheck < 0.05 {
                if !recentCursorPoints.isEmpty {
                    recentCursorPoints.removeAll()
                }
                return
            }
            lastIdleMouseCheck = nowMedia
        }

        if inSprite && !isHanging && !isFallingAngry {
            detectCursorPetOrDizzy(point: point)
        } else if !inSprite && !recentCursorPoints.isEmpty {
            recentCursorPoints.removeAll()
        }

        let hasEligibleTasks = !reminders.pendingReminders.isEmpty
            && monitor.activePopup == nil
            && reminders.activePrompt == nil
            && state.hangCountdown == nil
        guard hasEligibleTasks else {
            if state.isHoveringTasks { cancelHoverNow() }
            return
        }

        let inCard = state.isHoveringTasks && (panel?.frame.insetBy(dx: -4, dy: -6).contains(point) == true)

        if inSprite || inCard {
            hoverCloseWork?.cancel()
            hoverCloseWork = nil
            guard !state.isHoveringTasks && hoverOpenWork == nil && inSprite else { return }
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.hoverOpenWork = nil
                guard self.spriteHitRect().contains(NSEvent.mouseLocation),
                      !self.reminders.pendingReminders.isEmpty,
                      self.monitor.activePopup == nil,
                      self.reminders.activePrompt == nil,
                      !self.isDragging, !self.isParachuting else { return }
                self.state.isHoveringTasks = true
                self.syncPanelFrame()
            }
            hoverOpenWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.hoverDelay, execute: work)
        } else {
            hoverOpenWork?.cancel()
            hoverOpenWork = nil
            guard state.isHoveringTasks && hoverCloseWork == nil else { return }
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.hoverCloseWork = nil
                let now = NSEvent.mouseLocation
                let stillInSprite = self.spriteHitRect().contains(now)
                let stillInCard = self.panel?.frame.insetBy(dx: -4, dy: -6).contains(now) == true
                if !stillInSprite && !stillInCard {
                    self.state.isHoveringTasks = false
                    self.syncPanelFrame()
                }
            }
            hoverCloseWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.hoverCloseDelay, execute: work)
        }
    }

    private func detectCursorPetOrDizzy(point: NSPoint) {
        guard shootingUntil == nil else { return }
        let now = Date()
        recentCursorPoints.append((now, point.x))
        recentCursorPoints.removeAll { now.timeIntervalSince($0.date) > 0.85 }
        guard recentCursorPoints.count >= 6 else { return }

        var reversals = 0
        var lastDelta: CGFloat = 0
        var travel: CGFloat = 0
        for i in 1..<recentCursorPoints.count {
            let dx = recentCursorPoints[i].x - recentCursorPoints[i - 1].x
            travel += abs(dx)
            if abs(dx) >= 2.5 {
                if (lastDelta > 0 && dx < 0) || (lastDelta < 0 && dx > 0) {
                    reversals += 1
                }
                lastDelta = dx
            }
        }

        if reversals >= 4 && travel > 110 && dizzyUntil == nil {
            recentCursorPoints.removeAll()
            if registerAnnoyance() {
                return
            }
            dizzyUntil = now.addingTimeInterval(2.6)
            state.overrideActivity = .dizzy
            return
        }

        if reversals >= 2 && travel >= 28 && travel <= 95 && now.timeIntervalSince(lastPetFeedback) > 5.0 {
            recentCursorPoints.removeAll()
            lastPetFeedback = now
            pettingUntil = now.addingTimeInterval(2.2)
            state.overrideActivity = .petting
            MascotSoundEffect.play(.pet)
        }
    }

    private func cancelHoverNow() {
        hoverOpenWork?.cancel()
        hoverOpenWork = nil
        hoverCloseWork?.cancel()
        hoverCloseWork = nil
        if state.isHoveringTasks {
            state.isHoveringTasks = false
            syncPanelFrame()
        }
    }

    // MARK: Física de caminhada e paraquedas

    private func desiredPhysicsCadence() -> PhysicsCadence {
        if !activeBolts.isEmpty
            || subagentWindows.values.contains(where: { $0.state.isParachuting })
            || shootingUntil != nil
            || isFallingAngry
            || jumpState != nil
            || windowJumpState != nil
            || isParachuting {
            return .active
        }
        if isDragging || isSittingOnDock {
            return .idle
        }
        if isSittingOnWindow {
            return .windowTrack
        }
        if isHanging {
            if let releaseDate = hangReleaseDate,
               releaseDate.timeIntervalSinceNow <= Self.countdownThreshold + 1.5 {
                return .active
            }
            return .idle
        }
        if reminders.activePrompt != nil
            || celebrationUntil != nil
            || dizzyUntil != nil
            || pettingUntil != nil
            || reactionTestUntil != nil
            || angryUntil != nil
            || state.isHoveringTasks {
            return .idle
        }
        if pomodoro.isActive && monitor.activity == .walking {
            return .idle
        }
        if Preferences.mascotHardwareReactions && monitor.activity == .walking && hardwareReaction() != nil {
            return .idle
        }
        if Preferences.mascotMusicMode && music.isPlaying && monitor.activity == .walking {
            return .idle
        }
        if Preferences.desktopPetStayStill || Preferences.reduceMotion || monitor.activity != .walking {
            return .idle
        }
        return isPausedOnWalk ? .idle : .active
    }

    private func startPhysics() {
        let cadence = desiredPhysicsCadence()
        guard physicsTimer == nil || physicsCadence != cadence else { return }
        if physicsTimer == nil {
            lastPhysicsTimestamp = CACurrentMediaTime()
        }
        schedulePhysicsTimer(cadence: cadence)
    }

    private func stopPhysics() {
        physicsTimer?.invalidate()
        physicsTimer = nil
        physicsCadence = nil
    }

    private func updatePhysicsCadence(_ cadence: PhysicsCadence) {
        guard physicsTimer != nil, physicsCadence != cadence else { return }
        schedulePhysicsTimer(cadence: cadence)
    }

    private func ensureActivePhysicsIfNeeded() {
        guard Preferences.showDesktopPet, panel != nil else { return }
        if physicsTimer == nil {
            startPhysics()
        } else {
            updatePhysicsCadence(desiredPhysicsCadence())
        }
    }

    private func schedulePhysicsTimer(cadence: PhysicsCadence) {
        physicsTimer?.invalidate()
        physicsCadence = cadence
        if cadence == .active {
            lastPhysicsTimestamp = CACurrentMediaTime()
        }
        let timer = Timer.scheduledTimer(withTimeInterval: cadence.interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.stepPhysics() }
        }
        timer.tolerance = cadence.tolerance
        physicsTimer = timer
    }

    private func stepPhysics() {
        guard Preferences.showDesktopPet, let screen = targetScreen else { return }
        let nowMedia = CACurrentMediaTime()
        let dt = min(max(nowMedia - lastPhysicsTimestamp, 0.008), 0.12)
        lastPhysicsTimestamp = nowMedia
        defer {
            if physicsTimer != nil {
                updatePhysicsCadence(desiredPhysicsCadence())
            }
        }

        let floorY = baselineY(on: screen)
        let visible = screen.visibleFrame
        let minX = visible.minX + 64
        let maxX = max(minX, visible.maxX - 64)

        stepSubagents(floorY: floorY, dt: dt)
        stepBolts(dt: dt)

        if isDragging { return }

        if let until = shootingUntil {
            let now = Date()
            if now < until {
                let mouse = NSEvent.mouseLocation
                state.facingLeft = mouse.x < mascotCenterX
                if state.overrideActivity != .shooting {
                    state.overrideActivity = .shooting
                }
                if now >= nextShotAt {
                    nextShotAt = now.addingTimeInterval(Self.fireInterval)
                    spawnLaserBolt(toward: mouse)
                }
                return
            }
            shootingUntil = nil
            state.angryMessage = nil
            state.overrideActivity = (monitor.activity == .walking && Preferences.desktopPetStayStill) ? .idle : nil
            syncPanelFrame()
        }

        if isFallingAngry {
            fallVelocity += 1150 * CGFloat(dt)
            mascotBaseY -= fallVelocity * CGFloat(dt)
            state.overrideActivity = .angry
            if mascotBaseY <= floorY {
                mascotBaseY = floorY
                isFallingAngry = false
                fallVelocity = 0
                triggerAngryReaction()
            } else {
                syncPanelFrame()
            }
            return
        }

        if let until = angryUntil {
            if Date() < until {
                if state.overrideActivity != .angry {
                    state.overrideActivity = .angry
                }
                return
            }
            angryUntil = nil
            state.angryMessage = nil
            state.overrideActivity = (monitor.activity == .walking && Preferences.desktopPetStayStill) ? .idle : nil
            syncPanelFrame()
        }

        if var jump = jumpState {
            jump.elapsed += dt
            let t = min(1, jump.elapsed / Self.jumpDuration)
            let eased = t * (2 - t)
            let arcHeight = max(46, abs(jump.endY - jump.startY) * 0.35)
            mascotCenterX = jump.startX + (jump.endX - jump.startX) * CGFloat(eased)
            mascotBaseY = jump.startY + (jump.endY - jump.startY) * CGFloat(eased)
                + CGFloat(sin(t * .pi)) * arcHeight
            if t >= 1 {
                if let latestAnchor = dockAnchorProvider(),
                   let seat = seatPoint(for: latestAnchor, preferredX: jump.endX) {
                    seatImmediately(on: latestAnchor, seat: seat)
                } else {
                    jumpState = nil
                    knockOffDock()
                }
            } else {
                jumpState = jump
                syncPanelFrame()
            }
            return
        }

        if var wJump = windowJumpState {
            wJump.elapsed += dt
            let t = min(1, wJump.elapsed / Self.jumpDuration)
            let eased = t * (2 - t)
            let arcHeight = max(46, abs(wJump.endY - wJump.startY) * 0.30)
            mascotCenterX = wJump.startX + (wJump.endX - wJump.startX) * CGFloat(eased)
            mascotBaseY = wJump.startY + (wJump.endY - wJump.startY) * CGFloat(eased)
                + CGFloat(sin(t * .pi)) * arcHeight
            if t >= 1 {
                if let live = ActiveWindowTracker.window(withID: wJump.target.windowID) ?? ActiveWindowTracker.frontmostWindow(preferredScreen: currentScreen) {
                    let seat = windowSeatPosition(for: live, preferredX: wJump.endX)
                    seatImmediatelyOnWindow(target: live, seat: seat)
                } else {
                    windowJumpState = nil
                    dropFromWindowToFloor(floorY: floorY)
                }
            } else {
                windowJumpState = wJump
                syncPanelFrame()
            }
            return
        }

        if isSittingOnDock {
            if reminders.activePrompt != nil || monitor.activePopup != nil {
                state.overrideActivity = .asking
            } else if state.overrideActivity != .sitting {
                state.overrideActivity = .sitting
            }
            if let until = sitUntil, Date() >= until {
                isSittingOnDock = false
                sitUntil = nil
                seatedDockRect = nil
                seatedDockEdge = nil
                nextDockSitAllowed = Date().addingTimeInterval(Self.dockSitCooldown)
                panel?.level = .floating
                if mascotBaseY > floorY + 34 {
                    isParachuting = true
                    parachutePhase = 0
                    state.overrideActivity = .parachuting
                } else {
                    mascotBaseY = floorY
                    state.overrideActivity = (monitor.activity == .walking && Preferences.desktopPetStayStill) ? .idle : nil
                }
                syncPanelFrame()
            }
            return
        }

        if isSittingOnWindow {
            let now = Date()
            if !Preferences.mascotSitOnActiveWindow, let until = windowSitUntil, now >= until {
                dropFromWindowToFloor(floorY: floorY)
                return
            }
            if now >= nextWindowCheckAt {
                nextWindowCheckAt = now.addingTimeInterval(1.0)
                let ownPID = ProcessInfo.processInfo.processIdentifier
                let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0
                if Preferences.mascotSitOnActiveWindow,
                   frontPID > 0,
                   frontPID != ownPID,
                   frontPID != seatedWindowPID,
                   let front = ActiveWindowTracker.frontmostWindow(preferredScreen: currentScreen),
                   front.windowID != seatedWindowID {
                    sitOnActiveWindow(animated: true, target: front)
                    return
                }
                if let winID = seatedWindowID, let target = ActiveWindowTracker.window(withID: winID) {
                    let seat = windowSeatPosition(for: target, preferredX: mascotCenterX)
                    let targetLevel: NSWindow.Level = seat.useStatusBarLevel ? .statusBar : .floating
                    if abs(seat.x - mascotCenterX) > 0.5
                        || abs(seat.baseY - mascotBaseY) > 0.5
                        || currentScreen != target.screen
                        || panel?.level != targetLevel {
                        currentScreen = target.screen
                        mascotCenterX = seat.x
                        mascotBaseY = seat.baseY
                        panel?.level = targetLevel
                        syncPanelFrame()
                    }
                } else {
                    dropFromWindowToFloor(floorY: floorY)
                    return
                }
            }
            if reminders.activePrompt != nil || monitor.activePopup != nil {
                state.overrideActivity = .asking
            } else if state.overrideActivity != .sitting {
                state.overrideActivity = .sitting
            }
            return
        }

        if isHanging {
            if state.overrideActivity != .hanging {
                state.overrideActivity = .hanging
            }
            if let releaseDate = hangReleaseDate {
                let remaining = releaseDate.timeIntervalSinceNow
                if remaining <= 0 {
                    releaseFromTopWithParachute()
                    return
                } else if remaining <= Self.countdownThreshold {
                    let sec = max(1, Int(ceil(remaining)))
                    if state.hangCountdown != sec {
                        state.hangCountdown = sec
                        syncPanelFrame()
                    }
                } else if state.hangCountdown != nil {
                    state.hangCountdown = nil
                    syncPanelFrame()
                }
            }
            return
        }

        if isParachuting {
            parachutePhase += dt * 3.4
            let sway = CGFloat(sin(parachutePhase)) * 0.85
            mascotCenterX = max(minX, min(maxX, mascotCenterX + sway))
            mascotBaseY -= Self.parachuteSpeed * CGFloat(dt)

            if mascotBaseY <= floorY {
                mascotBaseY = floorY
                isParachuting = false
                state.overrideActivity = (monitor.activity == .walking && Preferences.desktopPetStayStill) ? .idle : nil
            }
            syncPanelFrame()
            return
        }

        if reminders.activePrompt != nil {
            if state.overrideActivity != .asking {
                state.overrideActivity = .asking
            }
            return
        }

        if let until = celebrationUntil {
            if Date() < until {
                if state.overrideActivity != .celebrating {
                    state.overrideActivity = .celebrating
                }
                return
            }
            celebrationUntil = nil
            state.overrideActivity = (monitor.activity == .walking && Preferences.desktopPetStayStill) ? .idle : nil
        }

        if let until = dizzyUntil {
            if Date() < until {
                if state.overrideActivity != .dizzy {
                    state.overrideActivity = .dizzy
                }
                return
            }
            dizzyUntil = nil
            state.overrideActivity = (monitor.activity == .walking && Preferences.desktopPetStayStill) ? .idle : nil
        }

        if let until = pettingUntil {
            if Date() < until {
                if state.overrideActivity != .petting {
                    state.overrideActivity = .petting
                }
                return
            }
            pettingUntil = nil
            state.overrideActivity = (monitor.activity == .walking && Preferences.desktopPetStayStill) ? .idle : nil
        }

        if let until = reactionTestUntil, let testPose = reactionTestActivity {
            if Date() < until {
                if state.overrideActivity != testPose {
                    state.overrideActivity = testPose
                }
                return
            }
            reactionTestUntil = nil
            reactionTestActivity = nil
            state.overrideActivity = (monitor.activity == .walking && Preferences.desktopPetStayStill) ? .idle : nil
        }

        if state.isHoveringTasks {
            if monitor.activity == .walking {
                state.overrideActivity = .idle
            }
            return
        }

        if pomodoro.isActive && monitor.activity == .walking {
            let targetPose: MascotActivity = pomodoro.phase == .focus ? .focusing : .idle
            if state.overrideActivity != targetPose {
                state.overrideActivity = targetPose
            }
            return
        }

        if Preferences.mascotHardwareReactions && monitor.activity == .walking {
            if let reaction = hardwareReaction() {
                if state.overrideActivity != reaction {
                    state.overrideActivity = reaction
                }
                return
            }
        }

        if Preferences.mascotMusicMode && music.isPlaying && monitor.activity == .walking {
            if state.overrideActivity != .dancing {
                state.overrideActivity = .dancing
            }
            return
        }

        if Preferences.mascotSitOnActiveWindow && Date() >= nextWindowSitAllowed && monitor.activity == .walking {
            if let target = ActiveWindowTracker.frontmostWindow(preferredScreen: screen) {
                nextWindowSitAllowed = Date().addingTimeInterval(4.0)
                sitOnActiveWindow(animated: true, target: target)
                return
            }
            nextWindowSitAllowed = Date().addingTimeInterval(1.5)
        }

        if Preferences.desktopPetStayStill || Preferences.reduceMotion {
            state.overrideActivity = monitor.activity == .walking ? .idle : nil
            return
        }

        guard monitor.activity == .walking else {
            state.overrideActivity = nil
            return
        }

        let now = Date()
        if now >= nextWalkToggle {
            isPausedOnWalk.toggle()
            let duration = isPausedOnWalk
                ? Double.random(in: 2.2...4.5)
                : Double.random(in: 5.0...10.0)
            nextWalkToggle = now.addingTimeInterval(duration)
            if !isPausedOnWalk && Double.random(in: 0...1) < 0.35 {
                direction *= -1
            }
        }

        if isPausedOnWalk {
            state.overrideActivity = .idle
            return
        }

        state.overrideActivity = .walking
        let speed = Preferences.mascotWalkSpeed.pointsPerSecond * state.appearance.extra.walkSpeedMultiplier
        mascotCenterX += direction * speed * CGFloat(dt)
        if mascotCenterX <= minX {
            mascotCenterX = minX
            direction = 1
        } else if mascotCenterX >= maxX {
            mascotCenterX = maxX
            direction = -1
        }
        state.facingLeft = direction < 0

        if now >= nextDockSitAllowed,
           let anchor = dockAnchorProvider(),
           anchor.screen == screen {
            switch anchor.edge {
            case .bottom:
                if mascotCenterX >= anchor.railRect.minX - 18 && mascotCenterX <= anchor.railRect.maxX + 18 {
                    sitOnDock(animated: true)
                    return
                }
            case .right:
                if mascotCenterX >= maxX - 18 {
                    sitOnDock(animated: true)
                    return
                }
            case .left:
                if mascotCenterX <= minX + 18 {
                    sitOnDock(animated: true)
                    return
                }
            case .top:
                break
            }
        }

        syncPanelFrame()
    }

    private func dropFromWindowToFloor(floorY: CGFloat) {
        isSittingOnWindow = false
        seatedWindowID = nil
        seatedWindowPID = 0
        windowSitUntil = nil
        windowJumpState = nil
        nextWindowSitAllowed = Date().addingTimeInterval(20)
        panel?.level = .floating
        if mascotBaseY > floorY + 34 {
            isParachuting = true
            parachutePhase = 0
            state.overrideActivity = .parachuting
        } else {
            mascotBaseY = floorY
            state.overrideActivity = (monitor.activity == .walking && Preferences.desktopPetStayStill) ? .idle : nil
        }
        syncPanelFrame()
        ensureActivePhysicsIfNeeded()
    }

    private func hardwareReaction() -> MascotActivity? {
        if Preferences.mascotSleepIdleMinutes > 0 {
            let nowMedia = CACurrentMediaTime()
            if nowMedia - lastIdleTimeCheck >= 2.0 {
                lastIdleTimeCheck = nowMedia
                let idleThreshold = TimeInterval(Preferences.mascotSleepIdleMinutes * 60)
                let idleSeconds = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
                cachedSystemIdleSleeping = idleSeconds >= idleThreshold
            }
            if cachedSystemIdleSleeping {
                return .sleeping
            }
        } else {
            cachedSystemIdleSleeping = false
        }
        if memory.thermal == .serious || memory.thermal == .critical || (memory.cpu?.percent ?? 0) >= 80 {
            return .sweating
        }
        if let battery = memory.battery, !battery.isPluggedIn && battery.percent <= 15 {
            return .lowBattery
        }
        return nil
    }

    private func syncPanelFrame() {
        guard let panel else { return }
        var size: NSSize
        if monitor.activePopup != nil
            || reminders.activePrompt != nil
            || (state.isHoveringTasks && !reminders.pendingReminders.isEmpty) {
            size = Self.popupSize
        } else if monitor.statusInfo != nil
            || state.dragTargetLabel != nil
            || state.hangCountdown != nil
            || state.angryMessage != nil
            || pomodoro.isActive {
            size = Self.statusSize
        } else {
            size = Self.compactSize
        }

        if Preferences.mascotScale == .large {
            size.height += 22
            if size.width <= Self.compactSize.width {
                size.width += 24
            }
        }

        var originX = round(mascotCenterX - size.width / 2)
        // Ao exibir um bubble largo, mantém dentro da borda da tela ativa sem cortar.
        if !isDragging, let screen = targetScreen {
            let visible = screen.visibleFrame
            let minOriginX = visible.minX + 6
            let maxOriginX = max(minOriginX, visible.maxX - size.width - 6)
            originX = min(max(originX, minOriginX), maxOriginX)
        }
        let pointerOffset = mascotCenterX - (originX + size.width / 2)
        if abs(state.mascotOffsetX - pointerOffset) > 0.5 {
            state.mascotOffsetX = pointerOffset
        }

        let originY: CGFloat
        if isHanging, let screen = targetScreen {
            originY = round(screen.frame.maxY - size.height)
        } else {
            originY = round(mascotBaseY)
        }

        let frame = NSRect(origin: NSPoint(x: originX, y: originY), size: size)
        if panel.frame != frame {
            panel.setFrame(frame, display: true)
        }
    }

    // MARK: Pool de mini-robôs subagentes

    private func syncSubagents(_ agents: [SubagentPet]) {
        guard Preferences.showDesktopPet else {
            clearSubagentWindows()
            return
        }

        let activeIds = Set(agents.map(\.id))
        for (id, entry) in subagentWindows where !activeIds.contains(id) {
            entry.panel.orderOut(nil)
            subagentWindows.removeValue(forKey: id)
        }

        guard let screen = targetScreen else { return }
        let visible = screen.visibleFrame
        let floorY = baselineY(on: screen)
        let offsets: [CGFloat] = [-92, 92, -166, 166]

        for (index, agent) in agents.enumerated() where subagentWindows[agent.id] == nil {
            let offset = offsets[index % offsets.count]
            let targetX = max(visible.minX + 56, min(mascotCenterX + offset, visible.maxX - 56))
            let startY = floorY + 170

            let subState = SubagentPetViewState(label: agent.label, style: agent.style, isParachuting: true)
            let subPanel = makeSubagentPanel(state: subState)
            let frame = NSRect(x: round(targetX - Self.subagentSize.width / 2),
                               y: round(startY),
                               width: Self.subagentSize.width,
                               height: Self.subagentSize.height)
            subPanel.setFrame(frame, display: true)
            subPanel.orderFrontRegardless()

            subagentWindows[agent.id] = SubagentWindowEntry(
                panel: subPanel,
                state: subState,
                centerX: targetX,
                currentY: startY,
                phase: Double(index) * 1.1
            )
        }
        ensureActivePhysicsIfNeeded()
    }

    private func repositionSubagents(on screen: NSScreen) {
        let visible = screen.visibleFrame
        let floorY = baselineY(on: screen)
        let offsets: [CGFloat] = [-92, 92, -166, 166]

        for (index, key) in subagentWindows.keys.sorted().enumerated() {
            guard var entry = subagentWindows[key] else { continue }
            let targetX = max(visible.minX + 56, min(mascotCenterX + offsets[index % offsets.count], visible.maxX - 56))
            let startY = floorY + 165
            entry.centerX = targetX
            entry.currentY = startY
            entry.state.isParachuting = true
            entry.panel.setFrameOrigin(NSPoint(x: round(targetX - Self.subagentSize.width / 2), y: round(startY)))
            subagentWindows[key] = entry
        }
    }

    private func stepSubagents(floorY: CGFloat, dt: TimeInterval) {
        for (id, var entry) in subagentWindows {
            guard entry.state.isParachuting else { continue }
            entry.phase += dt * 3.6
            entry.currentY -= Self.parachuteSpeed * CGFloat(dt)
            let sway = CGFloat(sin(entry.phase)) * 0.55

            if entry.currentY <= floorY {
                entry.currentY = floorY
                entry.state.isParachuting = false
            }

            let origin = NSPoint(x: round(entry.centerX + sway - Self.subagentSize.width / 2),
                                 y: round(entry.currentY))
            entry.panel.setFrameOrigin(origin)
            subagentWindows[id] = entry
        }
    }

    private func clearSubagentWindows() {
        for (_, entry) in subagentWindows {
            entry.panel.orderOut(nil)
        }
        subagentWindows.removeAll()
    }

    // MARK: Construção dos NSPanels e Arraste entre Monitores

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero,
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false

        let rootView = DesktopPetView(monitor: monitor,
                                      reminders: reminders,
                                      pomodoro: pomodoro,
                                      state: state,
                                      onDropNow: { [weak self] in self?.releaseFromTopWithParachute() },
                                      onOpenReminders: onOpenReminders)
        let host = PetHostingView(rootView: rootView)
        host.sizingOptions = []
        host.isHanging = { [weak self] in self?.isHanging == true }
        host.onDragStart = { [weak self] in
            guard let self else { return }
            self.cancelHoverNow()
            self.celebrationUntil = nil
            self.draggedOffDock = self.isSittingOnDock
            self.isSittingOnDock = false
            self.sitUntil = nil
            self.seatedDockRect = nil
            self.seatedDockEdge = nil
            self.isSittingOnWindow = false
            self.seatedWindowID = nil
            self.seatedWindowPID = 0
            self.windowSitUntil = nil
            self.jumpState = nil
            self.windowJumpState = nil
            self.isFallingAngry = false
            self.angryUntil = nil
            self.shootingUntil = nil
            self.state.angryMessage = nil
            if self.isHanging {
                self.mascotBaseY = (self.panel?.frame.maxY ?? self.mascotBaseY) - 66
            }
            self.isDragging = true
            self.isParachuting = false
            self.isHanging = false
            self.state.isHanging = false
            self.hangReleaseDate = nil
            self.state.hangCountdown = nil
            self.state.overrideActivity = nil
            self.state.dragTargetLabel = nil
            self.state.dragWillHang = false
            self.state.dragWillSit = false
            self.panel?.level = .statusBar
        }
        host.onDrag = { [weak self] deltaX, deltaY, startCenterX, startBaseY in
            guard let self else { return }
            let bounds = self.allScreensUnionFrame()
            let proposedX = startCenterX + deltaX
            let proposedY = startBaseY + deltaY
            self.mascotCenterX = max(bounds.minX + 48, min(bounds.maxX - 48, proposedX))
            self.mascotBaseY = max(bounds.minY + 4, min(bounds.maxY - 48, proposedY))
            if abs(deltaX) > 2 {
                self.state.facingLeft = deltaX < 0
            }

            let mousePoint = NSEvent.mouseLocation
            let hovered = NSScreen.screens.first { $0.frame.contains(mousePoint) }
                ?? self.screenContaining(point: NSPoint(x: self.mascotCenterX, y: self.mascotBaseY))

            let nearTop = hovered.map { screen in
                (screen.frame.maxY - mousePoint.y) <= 72
                    || (screen.frame.maxY - (self.mascotBaseY + 56)) <= 48
            } ?? false
            let anchor = self.dockAnchorProvider()
            let nearDock = !nearTop && anchor.map {
                $0.edge != .top && $0.screen == hovered && $0.railRect.insetBy(dx: -36, dy: -36).contains(mousePoint)
            } ?? false
            let hoveredWindow = (!nearTop && !nearDock) ? ActiveWindowTracker.windowUnderTopEdge(point: mousePoint) : nil
            let switchedScreen = hovered != nil && hovered != self.currentScreen && NSScreen.screens.count > 1

            self.state.dragWillHang = nearTop
            self.state.dragWillSit = nearDock || hoveredWindow != nil
            if nearTop {
                self.state.overrideActivity = .hanging
            } else if nearDock || hoveredWindow != nil {
                self.state.overrideActivity = .sitting
            } else {
                self.state.overrideActivity = nil
            }

            if nearTop, let hovered {
                self.state.dragTargetLabel = switchedScreen
                    ? "\(L("Hang at top")) · \(hovered.localizedName)"
                    : L("Hang at top")
            } else if nearDock {
                self.state.dragTargetLabel = L("Sit on status dock")
            } else if let hoveredWindow {
                self.state.dragTargetLabel = L("Sit on %@", hoveredWindow.appName)
            } else if switchedScreen, let hovered {
                self.state.dragTargetLabel = L("Drop on %@", hovered.localizedName)
            } else {
                self.state.dragTargetLabel = nil
            }
            self.syncPanelFrame()
        }
        host.onDragEnd = { [weak self] in
            guard let self else { return }
            self.isDragging = false
            self.state.dragTargetLabel = nil
            self.state.dragWillHang = false
            self.state.dragWillSit = false

            let mousePoint = NSEvent.mouseLocation
            let dropScreen = NSScreen.screens.first { $0.frame.contains(mousePoint) }
                ?? self.screenContaining(point: NSPoint(x: self.mascotCenterX, y: self.mascotBaseY))
                ?? self.targetScreen

            guard let dropScreen else { return }
            let switchedScreen = dropScreen != self.currentScreen
            let nearTop = (dropScreen.frame.maxY - mousePoint.y) <= 72
                || (dropScreen.frame.maxY - (self.mascotBaseY + 56)) <= 48

            if nearTop {
                self.draggedOffDock = false
                self.hangAtTop(on: dropScreen, centerX: self.mascotCenterX)
                if switchedScreen && !self.subagentWindows.isEmpty {
                    self.repositionSubagents(on: dropScreen)
                }
                return
            }

            if let anchor = self.dockAnchorProvider(),
               anchor.edge != .top,
               anchor.screen == dropScreen,
               anchor.railRect.insetBy(dx: -36, dy: -36).contains(mousePoint),
               let seat = self.seatPoint(for: anchor, preferredX: self.mascotCenterX) {
                self.draggedOffDock = false
                self.currentScreen = dropScreen
                Preferences.desktopPetScreenName = dropScreen.localizedName
                self.seatImmediately(on: anchor, seat: seat)
                if switchedScreen && !self.subagentWindows.isEmpty {
                    self.repositionSubagents(on: dropScreen)
                }
                return
            }

            if let targetWindow = ActiveWindowTracker.windowUnderTopEdge(point: mousePoint) {
                self.draggedOffDock = false
                let seat = self.windowSeatPosition(for: targetWindow, preferredX: self.mascotCenterX)
                self.seatImmediatelyOnWindow(target: targetWindow, seat: seat)
                if switchedScreen && !self.subagentWindows.isEmpty {
                    self.repositionSubagents(on: dropScreen)
                }
                return
            }

            if self.draggedOffDock {
                self.draggedOffDock = false
                self.currentScreen = dropScreen
                Preferences.desktopPetScreenName = dropScreen.localizedName
                let visible = dropScreen.visibleFrame
                let minX = visible.minX + 64
                let maxX = max(minX, visible.maxX - 64)
                self.mascotCenterX = max(minX, min(maxX, self.mascotCenterX))
                self.knockOffDock()
                if switchedScreen && !self.subagentWindows.isEmpty {
                    self.repositionSubagents(on: dropScreen)
                }
                return
            }

            self.panel?.level = .floating
            self.currentScreen = dropScreen
            Preferences.desktopPetScreenName = dropScreen.localizedName

            let visible = dropScreen.visibleFrame
            let minX = visible.minX + 64
            let maxX = max(minX, visible.maxX - 64)
            self.mascotCenterX = max(minX, min(maxX, self.mascotCenterX))

            let floorY = self.baselineY(on: dropScreen)
            if self.mascotBaseY > floorY + 18 || switchedScreen {
                if self.mascotBaseY < floorY + 60 {
                    self.mascotBaseY = floorY + 140
                }
                self.isParachuting = true
                self.parachutePhase = 0
                self.state.overrideActivity = .parachuting
            } else {
                self.mascotBaseY = floorY
                self.state.overrideActivity = (self.monitor.activity == .walking && Preferences.desktopPetStayStill) ? .idle : nil
            }

            self.syncPanelFrame()
            if switchedScreen && !self.subagentWindows.isEmpty {
                self.repositionSubagents(on: dropScreen)
            }
            self.ensureActivePhysicsIfNeeded()
        }
        host.currentOrigin = { [weak self] in
            guard let self else { return (260, 60) }
            if self.isHanging {
                return (self.mascotCenterX, (self.panel?.frame.maxY ?? self.mascotBaseY) - 66)
            }
            return (self.mascotCenterX, self.mascotBaseY)
        }
        host.onSingleClick = { [weak self] in
            self?.playClickReaction()
        }
        host.onDoubleClick = { [weak self] in
            self?.onOpenCustomizer()
        }
        host.onMenu = { [weak self, weak host] in
            guard let self, let host else { return }
            self.showPetMenu(anchoredTo: host)
        }
        panel.contentView = host
        return panel
    }

    private func allScreensUnionFrame() -> NSRect {
        NSScreen.screens.reduce(NSRect.zero) { partial, screen in
            partial.isEmpty ? screen.frame : partial.union(screen.frame)
        }
    }

    private func screenContaining(point: NSPoint) -> NSScreen? {
        if let direct = NSScreen.screens.first(where: { $0.frame.contains(point) }) {
            return direct
        }
        // Fallback: tela cujo centro está mais próximo
        return NSScreen.screens.min { a, b in
            let da = hypot(a.frame.midX - point.x, a.frame.midY - point.y)
            let db = hypot(b.frame.midX - point.x, b.frame.midY - point.y)
            return da < db
        }
    }

    private func makeSubagentPanel(state: SubagentPetViewState) -> NSPanel {
        let panel = NSPanel(contentRect: .zero,
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        let host = NSHostingView(rootView: SubagentPetView(state: state))
        host.sizingOptions = []
        panel.contentView = host
        return panel
    }

    private func playClickReaction() {
        if isHanging {
            if state.hangCountdown != nil {
                releaseFromTopWithParachute()
            } else if monitor.activePopup != nil || monitor.statusInfo != nil {
                monitor.focusClaudeHostApp()
            } else if !reminders.pendingReminders.isEmpty {
                onOpenReminders()
            }
            return
        }
        if monitor.activePopup != nil || monitor.statusInfo != nil {
            monitor.focusClaudeHostApp()
            return
        }
        if reminders.activePrompt != nil {
            return
        }
        if !reminders.pendingReminders.isEmpty {
            onOpenReminders()
            return
        }

        if shootingUntil != nil {
            shootingUntil = Date().addingTimeInterval(3.0)
            spawnLaserBolt(toward: NSEvent.mouseLocation)
            return
        }

        // Cutucar o mascote 3 vezes seguidas deixa ele furioso com blaster laser
        if registerAnnoyance() {
            return
        }
        if annoyTimestamps.count == 1 {
            triggerAngryReaction(
                duration: 2.4,
                customMessage: L("Hey! Stop poking me… (1/3) 😠"),
                trackAnnoyance: false
            )
        } else {
            triggerAngryReaction(
                duration: 2.8,
                customMessage: L("Last warning!! Don't push it… (2/3) 💢"),
                trackAnnoyance: false
            )
        }
    }

    private func spawnLaserBolt(toward target: NSPoint) {
        let startX = mascotCenterX + (state.facingLeft ? -26 : 26)
        let startY = mascotBaseY + 26
        let baseAngle = Double(atan2(target.y - startY, target.x - startX))
        let spread = Double.random(in: -0.09...0.09)
        let angle = baseAngle + spread
        let speed: CGFloat = 980
        let vx = CGFloat(cos(angle)) * speed
        let vy = CGFloat(sin(angle)) * speed

        let boltColor: Color = (shotCounter % 3 == 0)
            ? Color(red: 56 / 255, green: 217 / 255, blue: 248 / 255)
            : Color(red: 251 / 255, green: 146 / 255, blue: 60 / 255)
        if shotCounter % 2 == 0 {
            MascotSoundEffect.play(.laser)
        }
        shotCounter += 1

        let size: CGFloat = 28
        let panel = NSPanel(contentRect: NSRect(x: startX - size / 2, y: startY - size / 2, width: size, height: size),
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.contentView = NSHostingView(rootView: LaserBoltView(angleRadians: -angle, color: boltColor))
        panel.orderFrontRegardless()

        activeBolts.append(LaserBolt(panel: panel, x: startX, y: startY, vx: vx, vy: vy, life: 0, maxLife: 1.05))
        if activeBolts.count > 14 {
            let dropped = activeBolts.removeFirst()
            dropped.panel.orderOut(nil)
            dropped.panel.close()
        }
    }

    private func stepBolts(dt: TimeInterval) {
        guard !activeBolts.isEmpty else { return }
        let dtCG = CGFloat(dt)
        let bounds = allScreensUnionFrame().insetBy(dx: -40, dy: -40)
        var remaining: [LaserBolt] = []
        for var bolt in activeBolts {
            bolt.x += bolt.vx * dtCG
            bolt.y += bolt.vy * dtCG
            bolt.life += dt
            if bolt.life >= bolt.maxLife || !bounds.contains(NSPoint(x: bolt.x, y: bolt.y)) {
                bolt.panel.orderOut(nil)
                bolt.panel.close()
            } else {
                bolt.panel.setFrameOrigin(NSPoint(x: bolt.x - 14, y: bolt.y - 14))
                remaining.append(bolt)
            }
        }
        activeBolts = remaining
    }

    private func showPetMenu(anchoredTo view: NSView) {
        let menu = NSMenu()

        let customizer = NSMenuItem(title: L("Customize mascot…"),
                                    action: #selector(PetMenuTarget.openCustomizer),
                                    keyEquivalent: "")
        let target = PetMenuTarget(
            onOpenCustomizer: onOpenCustomizer,
            onOpenReminders: onOpenReminders,
            onQuickReminder: onQuickReminder,
            onPomodoroFocus: { [weak self] in self?.pomodoro.startFocus() },
            onPomodoroBreak: { [weak self] in self?.pomodoro.startBreak() },
            onPomodoroPause: { [weak self] in self?.pomodoro.togglePause() },
            onPomodoroStop: { [weak self] in self?.pomodoro.stop() },
            onToggleSounds: { Preferences.mascotSoundsEnabled.toggle() },
            onToggleHardwareReactions: { Preferences.mascotHardwareReactions.toggle() },
            onToggleHooks: onToggleHooks,
            onHidePet: onHidePet,
            onMoveToScreen: { [weak self] screen in self?.moveToScreen(screen) },
            onToggleStayStill: { [weak self] in self?.toggleStayStill() },
            onToggleHangTop: { [weak self] in
                guard let self else { return }
                if self.isHanging {
                    self.releaseFromTopWithParachute()
                } else {
                    self.hangAtTop()
                }
            },
            onSetHangDuration: { [weak self] duration in self?.updateHangDuration(duration) },
            onToggleSitDock: { [weak self] in
                guard let self else { return }
                if self.isSittingOnDock {
                    self.knockOffDock()
                } else {
                    self.sitOnDock(animated: true)
                }
            },
            onDemoAngry: { [weak self] in self?.triggerAngryReaction() },
            onDemoShoot: { [weak self] in self?.triggerShootingRampage() },
            onDemoDance: { [weak self] in self?.previewPose(.dancing) },
            onSitWindow: { [weak self] in
                guard let self else { return }
                if self.isSittingOnWindow {
                    if let screen = self.currentScreen ?? self.targetScreen {
                        self.dropFromWindowToFloor(floorY: self.baselineY(on: screen))
                    }
                } else {
                    self.sitOnActiveWindow(animated: true)
                }
            },
            onDemoSweat: { [weak self] in self?.previewPose(.sweating) },
            onDemoSleep: { [weak self] in self?.previewPose(.sleeping) },
            onDemoDizzy: { [weak self] in self?.previewPose(.dizzy) },
            onDemoPetting: { [weak self] in MascotSoundEffect.play(.pet); self?.previewPose(.petting) },
            onDemoHangCountdown: { [weak self] in self?.hangAtTop(countdownNow: true) },
            onDemoCoding: { [weak self] in self?.monitor.demoCoding() },
            onDemoQuestion: { [weak self] in self?.monitor.demoQuestion() },
            onDemoSubagent: { [weak self] in self?.monitor.demoSubagent() },
            onDemoRocket: { [weak self] in self?.monitor.demoCelebrate() },
            onDemoParachute: { [weak self] in self?.triggerParachuteDrop() },
            onDemoIdle: { [weak self] in self?.monitor.demoIdle() }
        )
        objc_setAssociatedObject(menu, &PetMenuTarget.assocKey, target, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)

        customizer.target = target
        menu.addItem(customizer)

        let pending = reminders.pendingCount
        let remindersTitle = pending > 0 ? L("Reminders (%d)…", pending) : L("Reminders…")
        let remindersItem = NSMenuItem(title: remindersTitle,
                                         action: #selector(PetMenuTarget.openReminders),
                                         keyEquivalent: "")
        remindersItem.target = target
        menu.addItem(remindersItem)

        let quickItem = NSMenuItem(title: L("Quick reminder… (⌥⌘R)"),
                                     action: #selector(PetMenuTarget.quickReminder),
                                     keyEquivalent: "")
        quickItem.target = target
        menu.addItem(quickItem)

        let focusParent = NSMenuItem(
            title: pomodoro.isActive
                ? L("Focus mode (%@)", pomodoro.formattedRemaining)
                : L("Focus mode (Pomodoro)"),
            action: nil,
            keyEquivalent: ""
        )
        let focusMenu = NSMenu()
        let startFocus = NSMenuItem(title: L("Start focus (%d min)", Preferences.pomodoroFocusMinutes),
                                    action: #selector(PetMenuTarget.pomodoroFocus),
                                    keyEquivalent: "")
        startFocus.target = target
        focusMenu.addItem(startFocus)
        let startBreak = NSMenuItem(title: L("Start break (%d min)", Preferences.pomodoroBreakMinutes),
                                    action: #selector(PetMenuTarget.pomodoroBreak),
                                    keyEquivalent: "")
        startBreak.target = target
        focusMenu.addItem(startBreak)
        if pomodoro.isActive {
            let pauseItem = NSMenuItem(title: pomodoro.isPaused ? L("Resume") : L("Pause"),
                                       action: #selector(PetMenuTarget.pomodoroPause),
                                       keyEquivalent: "")
            pauseItem.target = target
            focusMenu.addItem(pauseItem)
            let stopItem = NSMenuItem(title: L("Stop"),
                                      action: #selector(PetMenuTarget.pomodoroStop),
                                      keyEquivalent: "")
            stopItem.target = target
            focusMenu.addItem(stopItem)
        }
        focusParent.submenu = focusMenu
        menu.addItem(focusParent)

        let stayStillItem = NSMenuItem(title: L("Stay still"),
                                       action: #selector(PetMenuTarget.toggleStayStill),
                                       keyEquivalent: "")
        stayStillItem.target = target
        stayStillItem.state = Preferences.desktopPetStayStill ? .on : .off
        menu.addItem(stayStillItem)

        let hwItem = NSMenuItem(title: L("React to Mac hardware"),
                                action: #selector(PetMenuTarget.toggleHardwareReactions),
                                keyEquivalent: "")
        hwItem.target = target
        hwItem.state = Preferences.mascotHardwareReactions ? .on : .off
        menu.addItem(hwItem)

        let soundItem = NSMenuItem(title: L("Mascot sounds"),
                                   action: #selector(PetMenuTarget.toggleSounds),
                                   keyEquivalent: "")
        soundItem.target = target
        soundItem.state = Preferences.mascotSoundsEnabled ? .on : .off
        menu.addItem(soundItem)

        let hangTitle = isHanging ? L("Drop with parachute now") : L("Hang at top")
        let hangItem = NSMenuItem(title: hangTitle,
                                  action: #selector(PetMenuTarget.toggleHangTop),
                                  keyEquivalent: "")
        hangItem.target = target
        menu.addItem(hangItem)

        if isSittingOnDock {
            let knockItem = NSMenuItem(title: L("Knock off dock"),
                                       action: #selector(PetMenuTarget.toggleSitDock),
                                       keyEquivalent: "")
            knockItem.target = target
            menu.addItem(knockItem)
        } else if let anchor = dockAnchorProvider(), anchor.edge != .top {
            let sitItem = NSMenuItem(title: L("Sit on status dock"),
                                     action: #selector(PetMenuTarget.toggleSitDock),
                                     keyEquivalent: "")
            sitItem.target = target
            menu.addItem(sitItem)
        }

        let windowSitTitle = isSittingOnWindow ? L("Drop from window") : L("Sit on active window")
        let windowSitItem = NSMenuItem(title: windowSitTitle,
                                       action: #selector(PetMenuTarget.sitOnWindow),
                                       keyEquivalent: "")
        windowSitItem.target = target
        menu.addItem(windowSitItem)

        let timerParent = NSMenuItem(title: L("Hang timer"), action: nil, keyEquivalent: "")
        let timerMenu = NSMenu()
        let currentDuration = Preferences.desktopPetHangDuration
        for duration in Preferences.hangDurationChoices {
            let item = NSMenuItem(title: Self.describeHangDuration(duration),
                                  action: #selector(PetMenuTarget.setHangDuration(_:)),
                                  keyEquivalent: "")
            item.target = target
            item.representedObject = duration
            item.state = abs(duration - currentDuration) < 0.5 ? .on : .off
            timerMenu.addItem(item)
        }
        timerParent.submenu = timerMenu
        menu.addItem(timerParent)

        let screens = NSScreen.screens
        if screens.count > 1 {
            let screenParent = NSMenuItem(title: L("Move to screen"), action: nil, keyEquivalent: "")
            let screenMenu = NSMenu()
            for screen in screens {
                let item = NSMenuItem(title: screen.localizedName,
                                      action: #selector(PetMenuTarget.moveToScreen(_:)),
                                      keyEquivalent: "")
                item.target = target
                item.representedObject = screen
                item.state = screen == currentScreen ? .on : .off
                screenMenu.addItem(item)
            }
            screenParent.submenu = screenMenu
            menu.addItem(screenParent)
        }

        let hookTitle = ClaudeHooksInstaller.isInstalled
            ? L("Disconnect Claude Code hooks")
            : L("Connect Claude Code hooks")
        let hookItem = NSMenuItem(title: hookTitle,
                                  action: #selector(PetMenuTarget.toggleHooks),
                                  keyEquivalent: "")
        hookItem.target = target
        menu.addItem(hookItem)

        menu.addItem(.separator())

        let demoParent = NSMenuItem(title: L("Test animations"), action: nil, keyEquivalent: "")
        let demoMenu = NSMenu()
        let demos: [(String, Selector)] = [
            (L("Coding (coffee + laptop)"), #selector(PetMenuTarget.demoCoding)),
            (L("Question popup"), #selector(PetMenuTarget.demoQuestion)),
            (L("Spawn subagent"), #selector(PetMenuTarget.demoSubagent)),
            (L("Rocket launch"), #selector(PetMenuTarget.demoRocket)),
            (L("Parachute drop"), #selector(PetMenuTarget.demoParachute)),
            (L("Hang + countdown"), #selector(PetMenuTarget.demoHangCountdown)),
            (L("Sit on status dock"), #selector(PetMenuTarget.toggleSitDock)),
            (L("Angry reaction"), #selector(PetMenuTarget.demoAngry)),
            (L("Shoot"), #selector(PetMenuTarget.demoShoot)),
            (L("Dance"), #selector(PetMenuTarget.demoDance)),
            (L("Sweating"), #selector(PetMenuTarget.demoSweat)),
            (L("Sleeping"), #selector(PetMenuTarget.demoSleep)),
            (L("Petting"), #selector(PetMenuTarget.demoPetting)),
            (L("Dizzy"), #selector(PetMenuTarget.demoDizzy)),
            (L("Walk / Idle"), #selector(PetMenuTarget.demoIdle))
        ]
        for (title, sel) in demos {
            let item = NSMenuItem(title: title, action: sel, keyEquivalent: "")
            item.target = target
            demoMenu.addItem(item)
        }
        demoParent.submenu = demoMenu
        menu.addItem(demoParent)

        menu.addItem(.separator())

        let hideItem = NSMenuItem(title: L("Hide desktop mascot"),
                                  action: #selector(PetMenuTarget.hidePet),
                                  keyEquivalent: "")
        hideItem.target = target
        menu.addItem(hideItem)

        menu.popUp(positioning: nil, at: NSPoint(x: view.bounds.midX, y: view.bounds.maxY), in: view)
    }

    static func describeHangDuration(_ duration: TimeInterval) -> String {
        if duration <= 0 { return L("Never") }
        if duration < 60 { return L("%d seconds", Int(duration)) }
        let minutes = Int(duration / 60)
        return minutes == 1 ? L("1 minute") : L("%d minutes", minutes)
    }
}

// MARK: - Alvo de ações do menu contextual

@MainActor
private final class PetMenuTarget: NSObject {
    static var assocKey: UInt8 = 0

    let onOpenCustomizer: () -> Void
    let onOpenReminders: () -> Void
    let onQuickReminder: () -> Void
    let onPomodoroFocus: () -> Void
    let onPomodoroBreak: () -> Void
    let onPomodoroPause: () -> Void
    let onPomodoroStop: () -> Void
    let onToggleSounds: () -> Void
    let onToggleHardwareReactions: () -> Void
    let onToggleHooks: () -> Void
    let onHidePet: () -> Void
    let onMoveToScreen: (NSScreen) -> Void
    let onToggleStayStill: () -> Void
    let onToggleHangTop: () -> Void
    let onSetHangDuration: (TimeInterval) -> Void
    let onToggleSitDock: () -> Void
    let onDemoAngry: () -> Void
    let onDemoShoot: () -> Void
    let onDemoDance: () -> Void
    let onSitWindow: () -> Void
    let onDemoSweat: () -> Void
    let onDemoSleep: () -> Void
    let onDemoDizzy: () -> Void
    let onDemoPetting: () -> Void
    let onDemoHangCountdown: () -> Void
    let onDemoCoding: () -> Void
    let onDemoQuestion: () -> Void
    let onDemoSubagent: () -> Void
    let onDemoRocket: () -> Void
    let onDemoParachute: () -> Void
    let onDemoIdle: () -> Void

    init(onOpenCustomizer: @escaping () -> Void,
         onOpenReminders: @escaping () -> Void,
         onQuickReminder: @escaping () -> Void,
         onPomodoroFocus: @escaping () -> Void,
         onPomodoroBreak: @escaping () -> Void,
         onPomodoroPause: @escaping () -> Void,
         onPomodoroStop: @escaping () -> Void,
         onToggleSounds: @escaping () -> Void,
         onToggleHardwareReactions: @escaping () -> Void,
         onToggleHooks: @escaping () -> Void,
         onHidePet: @escaping () -> Void,
         onMoveToScreen: @escaping (NSScreen) -> Void,
         onToggleStayStill: @escaping () -> Void,
         onToggleHangTop: @escaping () -> Void,
         onSetHangDuration: @escaping (TimeInterval) -> Void,
         onToggleSitDock: @escaping () -> Void,
         onDemoAngry: @escaping () -> Void,
         onDemoShoot: @escaping () -> Void,
         onDemoDance: @escaping () -> Void,
         onSitWindow: @escaping () -> Void,
         onDemoSweat: @escaping () -> Void,
         onDemoSleep: @escaping () -> Void,
         onDemoDizzy: @escaping () -> Void,
         onDemoPetting: @escaping () -> Void,
         onDemoHangCountdown: @escaping () -> Void,
         onDemoCoding: @escaping () -> Void,
         onDemoQuestion: @escaping () -> Void,
         onDemoSubagent: @escaping () -> Void,
         onDemoRocket: @escaping () -> Void,
         onDemoParachute: @escaping () -> Void,
         onDemoIdle: @escaping () -> Void) {
        self.onOpenCustomizer = onOpenCustomizer
        self.onOpenReminders = onOpenReminders
        self.onQuickReminder = onQuickReminder
        self.onPomodoroFocus = onPomodoroFocus
        self.onPomodoroBreak = onPomodoroBreak
        self.onPomodoroPause = onPomodoroPause
        self.onPomodoroStop = onPomodoroStop
        self.onToggleSounds = onToggleSounds
        self.onToggleHardwareReactions = onToggleHardwareReactions
        self.onToggleHooks = onToggleHooks
        self.onHidePet = onHidePet
        self.onMoveToScreen = onMoveToScreen
        self.onToggleStayStill = onToggleStayStill
        self.onToggleHangTop = onToggleHangTop
        self.onSetHangDuration = onSetHangDuration
        self.onToggleSitDock = onToggleSitDock
        self.onDemoAngry = onDemoAngry
        self.onDemoShoot = onDemoShoot
        self.onDemoDance = onDemoDance
        self.onSitWindow = onSitWindow
        self.onDemoSweat = onDemoSweat
        self.onDemoSleep = onDemoSleep
        self.onDemoDizzy = onDemoDizzy
        self.onDemoPetting = onDemoPetting
        self.onDemoHangCountdown = onDemoHangCountdown
        self.onDemoCoding = onDemoCoding
        self.onDemoQuestion = onDemoQuestion
        self.onDemoSubagent = onDemoSubagent
        self.onDemoRocket = onDemoRocket
        self.onDemoParachute = onDemoParachute
        self.onDemoIdle = onDemoIdle
    }

    @objc func openCustomizer() { onOpenCustomizer() }
    @objc func openReminders() { onOpenReminders() }
    @objc func quickReminder() { onQuickReminder() }
    @objc func pomodoroFocus() { onPomodoroFocus() }
    @objc func pomodoroBreak() { onPomodoroBreak() }
    @objc func pomodoroPause() { onPomodoroPause() }
    @objc func pomodoroStop() { onPomodoroStop() }
    @objc func toggleSounds() { onToggleSounds() }
    @objc func toggleHardwareReactions() { onToggleHardwareReactions() }
    @objc func toggleHooks() { onToggleHooks() }
    @objc func hidePet() { onHidePet() }
    @objc func moveToScreen(_ sender: NSMenuItem) {
        if let screen = sender.representedObject as? NSScreen {
            onMoveToScreen(screen)
        }
    }
    @objc func toggleStayStill() { onToggleStayStill() }
    @objc func toggleHangTop() { onToggleHangTop() }
    @objc func setHangDuration(_ sender: NSMenuItem) {
        if let duration = sender.representedObject as? TimeInterval {
            onSetHangDuration(duration)
        }
    }
    @objc func demoHangCountdown() { onDemoHangCountdown() }
    @objc func toggleSitDock() { onToggleSitDock() }
    @objc func demoAngry() { onDemoAngry() }
    @objc func demoShoot() { onDemoShoot() }
    @objc func demoDance() { onDemoDance() }
    @objc func sitOnWindow() { onSitWindow() }
    @objc func demoSweat() { onDemoSweat() }
    @objc func demoSleep() { onDemoSleep() }
    @objc func demoDizzy() { onDemoDizzy() }
    @objc func demoPetting() { onDemoPetting() }
    @objc func demoCoding() { onDemoCoding() }
    @objc func demoQuestion() { onDemoQuestion() }
    @objc func demoSubagent() { onDemoSubagent() }
    @objc func demoRocket() { onDemoRocket() }
    @objc func demoParachute() { onDemoParachute() }
    @objc func demoIdle() { onDemoIdle() }
}

// MARK: - Estado e HostingView (arraste + clique)

@MainActor
private final class DesktopPetState: ObservableObject {
    @Published var appearance = MascotAppearance()
    @Published var overrideActivity: MascotActivity?
    @Published var facingLeft = false
    @Published var dragTargetLabel: String?
    @Published var dragWillHang = false
    @Published var dragWillSit = false
    @Published var angryMessage: String?
    @Published var isHanging = false
    @Published var isHoveringTasks = false
    @Published var hangCountdown: Int?
    @Published var mascotOffsetX: CGFloat = 0
    @Published var scale: MascotScale = .normal
}

private struct SubagentWindowEntry {
    let panel: NSPanel
    let state: SubagentPetViewState
    var centerX: CGFloat
    var currentY: CGFloat
    var phase: Double
}

@MainActor
private final class SubagentPetViewState: ObservableObject {
    @Published var label: String
    @Published var style: SubagentBotStyle
    @Published var isParachuting: Bool

    init(label: String, style: SubagentBotStyle, isParachuting: Bool) {
        self.label = label
        self.style = style
        self.isParachuting = isParachuting
    }
}

private final class PetHostingView: NSHostingView<DesktopPetView> {
    var currentOrigin: () -> (CGFloat, CGFloat) = { (260, 60) }
    var isHanging: () -> Bool = { false }
    var onDragStart: (() -> Void)?
    var onDrag: ((CGFloat, CGFloat, CGFloat, CGFloat) -> Void)?
    var onDragEnd: (() -> Void)?
    var onSingleClick: (() -> Void)?
    var onDoubleClick: (() -> Void)?
    var onMenu: (() -> Void)?

    private var dragStartMouse = NSPoint.zero
    private var dragStartMascot = (CGFloat(0), CGFloat(0))
    private var didDrag = false
    private var startedInSprite = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        let local = convert(event.locationInWindow, from: nil)
        if isHanging() {
            let yFromTop = isFlipped ? local.y : bounds.height - local.y
            startedInSprite = yFromTop <= 56
        } else {
            let yFromBottom = isFlipped ? bounds.height - local.y : local.y
            startedInSprite = yFromBottom <= 86
        }
        dragStartMouse = NSEvent.mouseLocation
        dragStartMascot = currentOrigin()
        didDrag = false
        if !startedInSprite {
            super.mouseDown(with: event)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard startedInSprite else {
            super.mouseDragged(with: event)
            return
        }
        let now = NSEvent.mouseLocation
        let dx = now.x - dragStartMouse.x
        let dy = now.y - dragStartMouse.y
        if !didDrag {
            guard hypot(dx, dy) > 4 else { return }
            didDrag = true
            NSCursor.closedHand.push()
            onDragStart?()
        }
        onDrag?(dx, dy, dragStartMascot.0, dragStartMascot.1)
    }

    override func mouseUp(with event: NSEvent) {
        if didDrag {
            NSCursor.pop()
            didDrag = false
            onDragEnd?()
            return
        }
        if !startedInSprite {
            super.mouseUp(with: event)
            return
        }
        if event.modifierFlags.contains(.control) {
            onMenu?()
        } else if event.clickCount >= 2 {
            onDoubleClick?()
        } else {
            onSingleClick?()
        }
    }

    override func rightMouseUp(with event: NSEvent) { onMenu?() }
}

// MARK: - SwiftUI Views do Mascote, Bubble Rico e Subagentes

private struct DesktopPetView: View {
    @ObservedObject var monitor: ClaudeActivityMonitor
    @ObservedObject var reminders: MascotReminderStore
    @ObservedObject var pomodoro: PomodoroManager
    @ObservedObject var state: DesktopPetState
    var onDropNow: () -> Void
    var onOpenReminders: () -> Void

    private var effectiveActivity: MascotActivity {
        state.overrideActivity ?? monitor.activity
    }

    var body: some View {
        if state.isHanging {
            VStack(spacing: 4) {
                PixelMascotSprite(
                    appearance: state.appearance,
                    activity: effectiveActivity,
                    facingLeft: state.facingLeft,
                    pixel: state.scale.pixelSize
                )
                .frame(height: round(50 * state.scale.multiplier), alignment: .top)
                .offset(x: state.mascotOffsetX, y: -round(20 * state.scale.multiplier))

                if let countdown = state.hangCountdown {
                    countdownBubble(countdown)
                        .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .top)))
                } else if let popup = monitor.activePopup {
                    speechBubble(popup, pointingUp: true)
                        .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .top)))
                } else if let reminder = reminders.activePrompt {
                    reminderBubble(reminder, pointingUp: true)
                        .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .top)))
                } else if state.isHoveringTasks && !reminders.pendingReminders.isEmpty {
                    openTasksBubble(pointingUp: true)
                        .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .top)))
                } else if pomodoro.isActive {
                    pomodoroBubble(pointingUp: true)
                        .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .top)))
                } else if let info = monitor.statusInfo {
                    activityBubble(info, pointingUp: true)
                        .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .top)))
                }

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        } else {
            VStack(spacing: 4) {
                Spacer(minLength: 0)

                if let targetLabel = state.dragTargetLabel {
                    dragTargetBubble(targetLabel, willHang: state.dragWillHang, willSit: state.dragWillSit)
                        .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .bottom)))
                } else if let popup = monitor.activePopup {
                    speechBubble(popup, pointingUp: false)
                        .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .bottom)))
                } else if let reminder = reminders.activePrompt {
                    reminderBubble(reminder, pointingUp: false)
                        .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .bottom)))
                } else if let angry = state.angryMessage {
                    angryBubble(angry)
                        .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .bottom)))
                } else if state.isHoveringTasks && !reminders.pendingReminders.isEmpty {
                    openTasksBubble(pointingUp: false)
                        .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .bottom)))
                } else if pomodoro.isActive {
                    pomodoroBubble(pointingUp: false)
                        .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .bottom)))
                } else if let info = monitor.statusInfo {
                    activityBubble(info, pointingUp: false)
                        .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .bottom)))
                }

                PixelMascotSprite(
                    appearance: state.appearance,
                    activity: effectiveActivity,
                    facingLeft: state.facingLeft,
                    pixel: state.scale.pixelSize
                )
                .frame(height: state.scale.frameHeight)
                .offset(x: state.mascotOffsetX)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
    }

    // MARK: Bubble ao vivo de atividade (UI obsidian + dot-matrix)

    private func activityBubble(_ info: MascotStatusInfo, pointingUp: Bool) -> some View {
        let accent = accentColor(info.accentKind)
        let pointerX = max(-96, min(96, state.mascotOffsetX))
        return VStack(spacing: 0) {
            if pointingUp {
                UpPointerTriangle()
                    .fill(Color.obsidianSurface)
                    .frame(width: 11, height: 6)
                    .offset(x: pointerX, y: 1)
            }

            HStack(alignment: .center, spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(accent.opacity(0.16))
                        .frame(width: 26, height: 26)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(accent.opacity(0.32), lineWidth: 0.75)
                        )
                    Image(systemName: info.symbol)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(accent)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(accent)
                            .frame(width: 5.5, height: 5.5)
                        Text(info.action)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        if info.showTimer {
                            ElapsedTimeBadge(since: info.startedAt)
                        }
                    }

                    if let detail = info.detail, !detail.isEmpty {
                        Text(detail)
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundColor(.white.opacity(0.72))
                            .lineLimit(2)
                            .truncationMode(.middle)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(width: 232, alignment: .leading)
            .background(
                ZStack {
                    Color.obsidianSurface
                    DotMatrixBackground(opacity: 0.08)
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.obsidianBorder, lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.45), radius: 10, x: 0, y: 4)
            .contentShape(Rectangle())
            .onTapGesture {
                monitor.focusClaudeHostApp()
            }

            if !pointingUp {
                DownPointerTriangle()
                    .fill(Color.obsidianSurface)
                    .frame(width: 11, height: 6)
                    .offset(x: pointerX, y: -1)
            }
        }
    }

    // MARK: Contagem regressiva antes do salto de paraquedas

    private func countdownBubble(_ seconds: Int) -> some View {
        let pointerX = max(-90, min(90, state.mascotOffsetX))
        return VStack(spacing: 0) {
            UpPointerTriangle()
                .fill(Color.obsidianSurface)
                .frame(width: 11, height: 6)
                .offset(x: pointerX, y: 1)

            HStack(spacing: 8) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.claudeOrange)

                Text(L("Dropping in"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white.opacity(0.92))

                Text("\(seconds)")
                    .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundColor(.black)
                    .frame(width: 22, height: 22)
                    .background(Color.claudeOrange, in: Circle())
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(
                ZStack {
                    Color.obsidianSurface
                    DotMatrixBackground(opacity: 0.08)
                }
            )
            .clipShape(Capsule())
            .overlay(Capsule().stroke(Color.claudeOrange.opacity(0.65), lineWidth: 1))
            .shadow(color: .black.opacity(0.45), radius: 10, x: 0, y: 4)
            .contentShape(Capsule())
            .onTapGesture(perform: onDropNow)
        }
    }

    // MARK: Indicador interativo ao arrastar (outro monitor, topo ou sentar no dock)

    private func dragTargetBubble(_ label: String, willHang: Bool, willSit: Bool) -> some View {
        let accent: Color = willHang ? .claudeOrange : (willSit ? .memoryAmber : .antigravityMint)
        let symbol = willHang ? "arrow.up.to.line" : (willSit ? "arrow.down.to.line" : "display")
        return VStack(spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: symbol)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(accent)
                Text(label)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(
                ZStack {
                    Color.obsidianSurface
                    DotMatrixBackground(opacity: 0.08)
                }
            )
            .clipShape(Capsule())
            .overlay(Capsule().stroke(accent.opacity(0.55), lineWidth: 1))
            .shadow(color: .black.opacity(0.45), radius: 10, x: 0, y: 4)

            DownPointerTriangle()
                .fill(Color.obsidianSurface)
                .frame(width: 10, height: 6)
                .offset(y: -1)
        }
    }

    // MARK: Balão bravo ao ser derrubado do dock

    private func angryBubble(_ message: String) -> some View {
        let pointerX = max(-96, min(96, state.mascotOffsetX))
        return VStack(spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(.red)
                Text(message)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(
                ZStack {
                    Color.obsidianSurface
                    DotMatrixBackground(opacity: 0.08)
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.red.opacity(0.65), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.45), radius: 10, x: 0, y: 4)

            DownPointerTriangle()
                .fill(Color.obsidianSurface)
                .frame(width: 11, height: 6)
                .offset(x: pointerX, y: -1)
        }
    }

    // MARK: Popup de Pergunta / Permissão

    private func speechBubble(_ popup: MascotPopup, pointingUp: Bool) -> some View {
        let dotColor = popup.kind == .permission ? Color.claudeOrange : Color.memoryAmber
        let pointerX = max(-110, min(110, state.mascotOffsetX))
        return VStack(spacing: 0) {
            if pointingUp {
                UpPointerTriangle()
                    .fill(Color.obsidianSurface)
                    .frame(width: 12, height: 7)
                    .offset(x: pointerX, y: 1)
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(dotColor)
                        .frame(width: 7, height: 7)
                    Text(popup.title)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.white)
                    Spacer()
                }

                Text(popup.message)
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.86))
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 8) {
                    Button(action: { monitor.focusClaudeHostApp() }) {
                        Text(L("Open Claude"))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(.black)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.claudeOrange, in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Button(action: { monitor.dismissPopup() }) {
                        Text(L("Dismiss"))
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.78))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.08), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(11)
            .frame(width: 268, alignment: .leading)
            .background(
                ZStack {
                    Color.obsidianSurface
                    DotMatrixBackground(opacity: 0.08)
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(Color.obsidianBorder, lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.45), radius: 12, x: 0, y: 5)

            if !pointingUp {
                DownPointerTriangle()
                    .fill(Color.obsidianSurface)
                    .frame(width: 12, height: 7)
                    .offset(x: pointerX, y: -1)
            }
        }
    }

    // MARK: Bubble de Lembrete de Atividade

    private func reminderBubble(_ reminder: MascotReminder, pointingUp: Bool) -> some View {
        let pointerX = max(-110, min(110, state.mascotOffsetX))
        return VStack(spacing: 0) {
            if pointingUp {
                UpPointerTriangle()
                    .fill(Color.obsidianSurface)
                    .frame(width: 12, height: 7)
                    .offset(x: pointerX, y: 1)
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color.memoryAmber)
                        .frame(width: 7, height: 7)
                    Text(L("Activity reminder"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.white)
                    Spacer()
                    ElapsedTimeBadge(since: reminder.createdAt)
                }

                Text(L("Did you finish “%@”?", reminder.title))
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.9))
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 8) {
                    Button(action: { reminders.markCompleted(reminder.id) }) {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 9.5, weight: .bold))
                            Text(L("Finished!"))
                        }
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(.black)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.antigravityMint, in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Button(action: { reminders.snooze(reminder.id) }) {
                        Text(L("Not yet (+%dm)", Preferences.reminderSnoozeMinutes))
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.82))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.08), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(11)
            .frame(width: 268, alignment: .leading)
            .background(
                ZStack {
                    Color.obsidianSurface
                    DotMatrixBackground(opacity: 0.08)
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(Color.memoryAmber.opacity(0.55), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.45), radius: 12, x: 0, y: 5)

            if !pointingUp {
                DownPointerTriangle()
                    .fill(Color.obsidianSurface)
                    .frame(width: 12, height: 7)
                    .offset(x: pointerX, y: -1)
            }
        }
    }

    // MARK: Card de Hover com Tarefas em Aberto

    private func openTasksBubble(pointingUp: Bool) -> some View {
        let pending = reminders.pendingReminders
        let pointerX = max(-110, min(110, state.mascotOffsetX))
        return VStack(spacing: 0) {
            if pointingUp {
                UpPointerTriangle()
                    .fill(Color.obsidianSurface)
                    .frame(width: 12, height: 7)
                    .offset(x: pointerX, y: 1)
            }

            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Image(systemName: "bell.badge.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.memoryAmber)
                    Text(L("Active tasks"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.white)
                    Text("\(pending.count)")
                        .font(.system(size: 9.5, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundColor(.black)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Color.memoryAmber, in: Capsule())
                    Spacer()
                    Button(action: onOpenReminders) {
                        Text(L("Manage"))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(.white.opacity(0.65))
                    }
                    .buttonStyle(.plain)
                }

                VStack(alignment: .leading, spacing: 5) {
                    ForEach(pending.prefix(4)) { item in
                        HStack(spacing: 7) {
                            Button {
                                reminders.markCompleted(item.id)
                            } label: {
                                Image(systemName: "circle")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundColor(.antigravityMint)
                            }
                            .buttonStyle(.plain)
                            .help(L("Finished!"))

                            Text(item.title)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.white.opacity(0.92))
                                .lineLimit(1)
                                .truncationMode(.tail)

                            Spacer(minLength: 4)

                            TimelineView(.periodic(from: .now, by: 1)) { context in
                                Text(L("in %@", remainingLabel(to: item.nextCheckAt, now: context.date)))
                                    .font(.system(size: 9.5, design: .rounded).monospacedDigit())
                                    .foregroundColor(.white.opacity(0.5))
                            }
                        }
                    }
                }

                if pending.count > 4 {
                    Button(action: onOpenReminders) {
                        Text(L("+%d more…", pending.count - 4))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(.memoryAmber)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(11)
            .frame(width: 268, alignment: .leading)
            .background(
                ZStack {
                    Color.obsidianSurface
                    DotMatrixBackground(opacity: 0.08)
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(Color.obsidianBorder, lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.45), radius: 12, x: 0, y: 5)

            if !pointingUp {
                DownPointerTriangle()
                    .fill(Color.obsidianSurface)
                    .frame(width: 12, height: 7)
                    .offset(x: pointerX, y: -1)
            }
        }
    }

    // MARK: Pílula Pomodoro (Foco / Pausa)

    private func pomodoroBubble(pointingUp: Bool) -> some View {
        let isFocus = pomodoro.phase == .focus
        let accent: Color = isFocus ? .claudeOrange : .antigravityMint
        let pointerX = max(-96, min(96, state.mascotOffsetX))
        return VStack(spacing: 0) {
            if pointingUp {
                UpPointerTriangle()
                    .fill(Color.obsidianSurface)
                    .frame(width: 11, height: 6)
                    .offset(x: pointerX, y: 1)
            }

            HStack(spacing: 8) {
                Circle()
                    .fill(accent)
                    .frame(width: 6.5, height: 6.5)

                Text(isFocus ? L("Focus") : L("Break"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(.white.opacity(0.88))

                Text(pomodoro.formattedRemaining)
                    .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundColor(accent)

                Button {
                    pomodoro.togglePause()
                } label: {
                    Image(systemName: pomodoro.isPaused ? "play.fill" : "pause.fill")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(.white.opacity(0.85))
                        .frame(width: 20, height: 20)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)

                Button {
                    pomodoro.stop()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.white.opacity(0.65))
                        .frame(width: 20, height: 20)
                        .background(Color.white.opacity(0.06), in: Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(
                ZStack {
                    Color.obsidianSurface
                    DotMatrixBackground(opacity: 0.08)
                }
            )
            .clipShape(Capsule())
            .overlay(Capsule().stroke(accent.opacity(0.55), lineWidth: 1))
            .shadow(color: .black.opacity(0.45), radius: 10, x: 0, y: 4)

            if !pointingUp {
                DownPointerTriangle()
                    .fill(Color.obsidianSurface)
                    .frame(width: 11, height: 6)
                    .offset(x: pointerX, y: -1)
            }
        }
    }

    private func remainingLabel(to date: Date, now: Date) -> String {
        let remaining = max(0, Int(ceil(date.timeIntervalSince(now))))
        let mins = remaining / 60
        let secs = remaining % 60
        if mins >= 60 { return "\(mins / 60)h \(mins % 60)m" }
        if mins > 0 { return "\(mins)m" }
        return "\(secs)s"
    }

    private func accentColor(_ kind: MascotStatusInfo.AccentKind) -> Color {
        switch kind {
        case .claude: return .claudeOrange
        case .mint: return .antigravityMint
        case .sky: return MascotColorPreset.sky.color
        case .amber: return .memoryAmber
        }
    }
}

private struct ElapsedTimeBadge: View {
    let since: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let elapsed = max(0, Int(context.date.timeIntervalSince(since)))
            let text = elapsed >= 60 ? "\(elapsed / 60)m \(elapsed % 60)s" : "\(elapsed)s"
            Text(text)
                .font(.system(size: 9.5, weight: .medium, design: .rounded).monospacedDigit())
                .foregroundColor(.white.opacity(0.45))
        }
    }
}

private struct DownPointerTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct UpPointerTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct SubagentPetView: View {
    @ObservedObject var state: SubagentPetViewState

    var body: some View {
        VStack(spacing: 2) {
            Spacer(minLength: 0)

            VStack(spacing: 0) {
                HStack(spacing: 4) {
                    Circle()
                        .fill(Color.antigravityMint)
                        .frame(width: 5, height: 5)
                    Text(state.label)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.92))
                        .lineLimit(1)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(
                    ZStack {
                        Color.obsidianSurface.opacity(0.96)
                        DotMatrixBackground(opacity: 0.06)
                    }
                )
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Color.obsidianBorder, lineWidth: 0.75))

                DownPointerTriangle()
                    .fill(Color.obsidianSurface.opacity(0.96))
                    .frame(width: 8, height: 4)
                    .offset(y: -0.5)
            }

            SubagentBotSprite(
                style: state.style,
                parachuting: state.isParachuting,
                pixel: 2.35
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }
}

private struct LaserBoltView: View {
    let angleRadians: Double
    let color: Color

    var body: some View {
        ZStack {
            Capsule()
                .fill(color.opacity(0.45))
                .frame(width: 22, height: 8)
                .blur(radius: 2.5)
            Capsule()
                .fill(color)
                .frame(width: 16, height: 4)
            Capsule()
                .fill(Color.white.opacity(0.95))
                .frame(width: 10, height: 2)
        }
        .rotationEffect(.radians(angleRadians))
        .frame(width: 28, height: 28)
    }
}
