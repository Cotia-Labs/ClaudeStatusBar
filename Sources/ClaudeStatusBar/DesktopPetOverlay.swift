import AppKit
import Combine
import SwiftUI

/// Mascote do Claude caminhando na base da tela, reagindo aos eventos do
/// Claude Code (codando com café + laptop, pensando, delegando com varinha +
/// subagentes de paraquedas, comemorando com foguete e abrindo popup quando o
/// Claude faz alguma pergunta ou pede permissão).
@MainActor
final class DesktopPetOverlay {
    static let compactSize = NSSize(width: 132, height: 112)
    static let popupSize = NSSize(width: 300, height: 228)
    static let subagentSize = NSSize(width: 100, height: 104)
    private static let tickInterval: TimeInterval = 1.0 / 30.0
    private static let walkSpeed: CGFloat = 42
    private static let parachuteSpeed: CGFloat = 78

    private let monitor: ClaudeActivityMonitor
    private let onOpenCustomizer: () -> Void
    private let onToggleHooks: () -> Void
    private let onHidePet: () -> Void

    private let state = DesktopPetState()
    private var panel: NSPanel?
    private var physicsTimer: Timer?
    private var screenObserver: NSObjectProtocol?
    private var cancellables: Set<AnyCancellable> = []

    // Estado físico do mascote principal
    private var mascotCenterX: CGFloat = 260
    private var mascotBaseY: CGFloat = 60
    private var direction: CGFloat = 1
    private var isPausedOnWalk = false
    private var nextWalkToggle = Date().addingTimeInterval(6)
    private var isParachuting = false
    private var parachutePhase: Double = 0
    private var isDragging = false

    // Pool de janelinhas para mini-robôs subagentes
    private var subagentWindows: [String: SubagentWindowEntry] = [:]

    init(monitor: ClaudeActivityMonitor,
         onOpenCustomizer: @escaping () -> Void,
         onToggleHooks: @escaping () -> Void,
         onHidePet: @escaping () -> Void) {
        self.monitor = monitor
        self.onOpenCustomizer = onOpenCustomizer
        self.onToggleHooks = onToggleHooks
        self.onHidePet = onHidePet

        state.appearance = Preferences.mascotAppearance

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
    }

    // MARK: Ciclo de vida

    func apply() {
        guard Preferences.showDesktopPet, let screen = targetScreen else {
            stopPhysics()
            panel?.orderOut(nil)
            clearSubagentWindows()
            return
        }

        state.appearance = Preferences.mascotAppearance
        let visible = screen.visibleFrame
        let minX = visible.minX + 64
        let maxX = max(minX, visible.maxX - 96)
        if mascotCenterX < minX || mascotCenterX > maxX {
            mascotCenterX = minX + (maxX - minX) * 0.35
        }
        if !isParachuting && !isDragging {
            mascotBaseY = baselineY(on: screen)
        }

        panel = panel ?? makePanel()
        syncPanelFrame()
        panel?.orderFrontRegardless()
        startPhysics()
    }

    func refreshAppearance() {
        state.appearance = Preferences.mascotAppearance
    }

    func triggerParachuteDrop() {
        guard Preferences.showDesktopPet, let screen = targetScreen else { return }
        mascotBaseY = baselineY(on: screen) + 220
        isParachuting = true
        parachutePhase = 0
        state.overrideActivity = .parachuting
        syncPanelFrame()
    }

    private var targetScreen: NSScreen? {
        NSScreen.main ?? NSScreen.screens.first
    }

    private func baselineY(on screen: NSScreen) -> CGFloat {
        screen.visibleFrame.minY + 4
    }

    private func handleActivityChange(_ newActivity: MascotActivity) {
        if isParachuting { return }
        state.overrideActivity = nil
        if newActivity == .asking {
            // Para imediatamente e olha para o centro da tela ao fazer uma pergunta.
            if let screen = targetScreen {
                state.facingLeft = mascotCenterX > screen.frame.midX
            }
        }
    }

    // MARK: Física de caminhada e paraquedas

    private func startPhysics() {
        guard physicsTimer == nil else { return }
        physicsTimer = Timer.scheduledTimer(withTimeInterval: Self.tickInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.stepPhysics() }
        }
        physicsTimer?.tolerance = 0.008
    }

    private func stopPhysics() {
        physicsTimer?.invalidate()
        physicsTimer = nil
    }

    private func stepPhysics() {
        guard Preferences.showDesktopPet, let screen = targetScreen else { return }
        let floorY = baselineY(on: screen)
        let visible = screen.visibleFrame
        let minX = visible.minX + 64
        let maxX = max(minX, visible.maxX - 96)

        // Atualiza subagentes caindo de paraquedas primeiro
        stepSubagents(floorY: floorY)

        if isDragging { return }

        // Queda suave de paraquedas após soltar no ar
        if isParachuting {
            parachutePhase += Self.tickInterval * 3.4
            let sway = CGFloat(sin(parachutePhase)) * 0.85
            mascotCenterX = max(minX, min(maxX, mascotCenterX + sway))
            mascotBaseY -= Self.parachuteSpeed * CGFloat(Self.tickInterval)

            if mascotBaseY <= floorY {
                mascotBaseY = floorY
                isParachuting = false
                state.overrideActivity = nil
            }
            syncPanelFrame()
            return
        }

        // Em Reduzir Movimento, mantém o mascote parado na posição escolhida.
        if Preferences.reduceMotion {
            state.overrideActivity = monitor.activity == .walking ? .idle : nil
            return
        }

        // Só caminha quando não está ocupado codando, perguntando, comemorando etc.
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
        let speed = Self.walkSpeed * state.appearance.extra.walkSpeedMultiplier
        mascotCenterX += direction * speed * CGFloat(Self.tickInterval)
        if mascotCenterX <= minX {
            mascotCenterX = minX
            direction = 1
        } else if mascotCenterX >= maxX {
            mascotCenterX = maxX
            direction = -1
        }
        state.facingLeft = direction < 0
        syncPanelFrame()
    }

    private func syncPanelFrame() {
        guard let panel else { return }
        let size = monitor.activePopup == nil ? Self.compactSize : Self.popupSize
        let origin = NSPoint(x: round(mascotCenterX - size.width / 2),
                             y: round(mascotBaseY))
        let frame = NSRect(origin: origin, size: size)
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
        let offsets: [CGFloat] = [-88, 88, -162, 162]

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
    }

    private func stepSubagents(floorY: CGFloat) {
        for (id, var entry) in subagentWindows {
            guard entry.state.isParachuting else { continue }
            entry.phase += Self.tickInterval * 3.6
            entry.currentY -= Self.parachuteSpeed * CGFloat(Self.tickInterval)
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

    // MARK: Construção dos NSPanels

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero,
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false

        let rootView = DesktopPetView(monitor: monitor, state: state)
        let host = PetHostingView(rootView: rootView)
        host.onDragStart = { [weak self] in
            guard let self else { return }
            self.isDragging = true
            self.isParachuting = false
            self.state.overrideActivity = nil
        }
        host.onDrag = { [weak self] deltaX, deltaY, startCenterX, startBaseY in
            guard let self, let screen = self.targetScreen else { return }
            let visible = screen.visibleFrame
            let minX = visible.minX + 54
            let maxX = max(minX, visible.maxX - 54)
            let minY = self.baselineY(on: screen)
            let maxY = visible.maxY - 90
            self.mascotCenterX = max(minX, min(maxX, startCenterX + deltaX))
            self.mascotBaseY = max(minY, min(maxY, startBaseY + deltaY))
            if abs(deltaX) > 2 {
                self.state.facingLeft = deltaX < 0
            }
            self.syncPanelFrame()
        }
        host.onDragEnd = { [weak self] in
            guard let self, let screen = self.targetScreen else { return }
            self.isDragging = false
            let floorY = self.baselineY(on: screen)
            if self.mascotBaseY > floorY + 18 {
                self.isParachuting = true
                self.parachutePhase = 0
                self.state.overrideActivity = .parachuting
            } else {
                self.mascotBaseY = floorY
                self.syncPanelFrame()
            }
        }
        host.currentOrigin = { [weak self] in
            guard let self else { return (260, 60) }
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
        panel.contentView = NSHostingView(rootView: SubagentPetView(state: state))
        return panel
    }

    private func playClickReaction() {
        if monitor.activePopup != nil {
            monitor.focusClaudeHostApp()
            return
        }
        guard monitor.activity == .walking, !isParachuting else { return }
        state.overrideActivity = .celebrating
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { [weak self] in
            guard let self, self.state.overrideActivity == .celebrating else { return }
            self.state.overrideActivity = nil
        }
    }

    private func showPetMenu(anchoredTo view: NSView) {
        let menu = NSMenu()

        let customizer = NSMenuItem(title: L("Customize mascot…"),
                                    action: #selector(PetMenuTarget.openCustomizer),
                                    keyEquivalent: "")
        let target = PetMenuTarget(
            onOpenCustomizer: onOpenCustomizer,
            onToggleHooks: onToggleHooks,
            onHidePet: onHidePet,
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
}

// MARK: - Alvo de ações do menu contextual

@MainActor
private final class PetMenuTarget: NSObject {
    static var assocKey: UInt8 = 0

    let onOpenCustomizer: () -> Void
    let onToggleHooks: () -> Void
    let onHidePet: () -> Void
    let onDemoCoding: () -> Void
    let onDemoQuestion: () -> Void
    let onDemoSubagent: () -> Void
    let onDemoRocket: () -> Void
    let onDemoParachute: () -> Void
    let onDemoIdle: () -> Void

    init(onOpenCustomizer: @escaping () -> Void,
         onToggleHooks: @escaping () -> Void,
         onHidePet: @escaping () -> Void,
         onDemoCoding: @escaping () -> Void,
         onDemoQuestion: @escaping () -> Void,
         onDemoSubagent: @escaping () -> Void,
         onDemoRocket: @escaping () -> Void,
         onDemoParachute: @escaping () -> Void,
         onDemoIdle: @escaping () -> Void) {
        self.onOpenCustomizer = onOpenCustomizer
        self.onToggleHooks = onToggleHooks
        self.onHidePet = onHidePet
        self.onDemoCoding = onDemoCoding
        self.onDemoQuestion = onDemoQuestion
        self.onDemoSubagent = onDemoSubagent
        self.onDemoRocket = onDemoRocket
        self.onDemoParachute = onDemoParachute
        self.onDemoIdle = onDemoIdle
    }

    @objc func openCustomizer() { onOpenCustomizer() }
    @objc func toggleHooks() { onToggleHooks() }
    @objc func hidePet() { onHidePet() }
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
}

private struct SubagentWindowEntry {
    let panel: NSPanel
    let state: SubagentPetViewState
    let centerX: CGFloat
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
        let yFromBottom = isFlipped ? bounds.height - local.y : local.y
        startedInSprite = yFromBottom <= 86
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

// MARK: - SwiftUI Views do Mascote, Popup e Subagentes

private struct DesktopPetView: View {
    @ObservedObject var monitor: ClaudeActivityMonitor
    @ObservedObject var state: DesktopPetState

    private var effectiveActivity: MascotActivity {
        state.overrideActivity ?? monitor.activity
    }

    var body: some View {
        VStack(spacing: 4) {
            Spacer(minLength: 0)

            if let popup = monitor.activePopup {
                speechBubble(popup)
                    .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .bottom)))
            } else if let caption = monitor.statusCaption, !caption.isEmpty {
                captionPill(caption)
            }

            PixelMascotSprite(
                appearance: state.appearance,
                activity: effectiveActivity,
                facingLeft: state.facingLeft,
                pixel: 2.5
            )
            .frame(height: 66)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }

    private func captionPill(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundColor(.white.opacity(0.92))
            .lineLimit(1)
            .truncationMode(.tail)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Color.obsidianSurface.opacity(0.94), in: Capsule())
            .overlay(Capsule().stroke(Color.obsidianBorder, lineWidth: 0.75))
            .shadow(color: .black.opacity(0.35), radius: 5, x: 0, y: 2)
    }

    private func speechBubble(_ popup: MascotPopup) -> some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(popup.kind == .permission ? Color.claudeOrange : Color.memoryAmber)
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

            DownPointerTriangle()
                .fill(Color.obsidianSurface)
                .frame(width: 12, height: 7)
                .offset(y: -1)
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

private struct SubagentPetView: View {
    @ObservedObject var state: SubagentPetViewState

    var body: some View {
        VStack(spacing: 3) {
            Spacer(minLength: 0)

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
            .padding(.vertical, 2.5)
            .background(Color.obsidianSurface.opacity(0.94), in: Capsule())
            .overlay(Capsule().stroke(Color.obsidianBorder, lineWidth: 0.75))

            SubagentBotSprite(
                style: state.style,
                parachuting: state.isParachuting,
                pixel: 2.35
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }
}
