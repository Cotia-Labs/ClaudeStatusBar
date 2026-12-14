import AppKit
import SwiftUI

/// Live Activity no notch do MacBook, no estilo Dynamic Island: compacta,
/// mostra a memória RAM do Mac à esquerda do notch e o mascote do Claude Code
/// com a porcentagem à direita; com o mouse em cima, desce um card escuro com
/// anéis circulares por serviço (Claude + Google Antigravity) e barra tátil de RAM.
@MainActor
final class NotchOverlay {
    /// Orelha esquerda (uso de memória do Mac): compacta para avançar o mínimo
    /// possível sobre os menus do app da frente, ainda cabendo ícone + "100%".
    static let leftEarWidth: CGFloat = 76
    /// Orelha direita (uso do Claude): cabe o mascote + "100%", sem quebrar.
    static let earWidth: CGFloat = 84
    static let singleExpandedWidth: CGFloat = 376
    static let dualExpandedWidth: CGFloat = 432
    static let baseExpandedHeight: CGFloat = 98
    /// Altura adicional do card expandido quando a barra tátil de memória está ativa.
    static let expandedMemoryExtraHeight: CGFloat = 34
    private static let hoverDelay: TimeInterval = 0.15
    private static let closeDelay: TimeInterval = 0.16

    private let store: UsageStore
    private let memory: MemoryMonitor
    private let onClick: (NSView) -> Void
    private let onMenu: (NSView) -> Void
    var onVisibilityChange: ((Bool) -> Void)?
    var canExpand: () -> Bool = { true }

    private(set) var isShowing = false
    private let state = NotchState()
    private var panel: NSPanel?
    private var compactFrame = NSRect.zero
    private var expandedFrame = NSRect.zero
    private var collapseWork: DispatchWorkItem?
    private var expandWork: DispatchWorkItem?
    private var closeWork: DispatchWorkItem?
    private var screenObserver: NSObjectProtocol?
    private var mouseMonitors: [Any] = []
    private var detailedMemoryActive = false

    init(store: UsageStore,
         memory: MemoryMonitor,
         onClick: @escaping (NSView) -> Void,
         onMenu: @escaping (NSView) -> Void) {
        self.store = store
        self.memory = memory
        self.onClick = onClick
        self.onMenu = onMenu

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.apply() }
        }
    }

    /// Há uma tela com notch conectada? Decide se a opção Notch aparece.
    static var isAvailable: Bool { notchedScreen != nil }

    private static var notchedScreen: NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 && $0.auxiliaryTopLeftArea != nil }
    }

    /// Mostra ou esconde conforme `Preferences.displayMode` e a tela atual.
    func apply() {
        guard Preferences.displayMode == .notch, let screen = Self.notchedScreen,
              let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea else {
            isShowing = false
            collapseNow()
            stopMouseMonitors()
            panel?.orderOut(nil)
            onVisibilityChange?(false)
            return
        }

        let showMemory = Preferences.showMemoryInNotch
        let showAntigravity = Preferences.showAntigravity
        state.showMemory = showMemory
        state.showAntigravity = showAntigravity

        state.notchHeight = screen.safeAreaInsets.top
        state.notchWidth = right.minX - left.maxX
        let top = screen.frame.maxY
        let centerX = screen.frame.minX + (left.maxX + right.minX) / 2

        let leftEar = state.leftEarWidth
        let rightEar = Self.earWidth
        let targetExpandedWidth = showAntigravity ? Self.dualExpandedWidth : Self.singleExpandedWidth
        let expandedWidth = max(targetExpandedWidth, state.notchWidth + 2 * max(leftEar, rightEar))
        let expandedHeight = Self.baseExpandedHeight + (showMemory ? Self.expandedMemoryExtraHeight : 0)
        state.expandedWidth = expandedWidth
        state.expandedHeight = expandedHeight

        compactFrame = NSRect(x: screen.frame.minX + left.maxX - leftEar,
                              y: top - state.notchHeight,
                              width: leftEar + state.notchWidth + rightEar,
                              height: state.notchHeight)
        expandedFrame = NSRect(x: centerX - expandedWidth / 2,
                               y: top - state.notchHeight - expandedHeight,
                               width: expandedWidth,
                               height: state.notchHeight + expandedHeight)

        panel = panel ?? makePanel()
        setWindow(expanded: state.expanded)
        panel?.orderFrontRegardless()
        isShowing = true
        onVisibilityChange?(true)
        watchMouse()
    }

    private func watchMouse() {
        guard mouseMonitors.isEmpty else { return }
        let handler: (NSEvent) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.mouseMoved() }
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

    /// `NSRect.contains` usa limite superior aberto (`y < maxY`), então encostar
    /// o cursor no topo físico da tela retornava `false` e causava abre/fecha.
    private func containsTopEdge(_ rect: NSRect, point: NSPoint) -> Bool {
        point.x >= rect.minX - 2 && point.x <= rect.maxX + 2
            && point.y >= rect.minY - 2 && point.y <= rect.maxY + 8
    }

    private func mouseMoved() {
        guard panel?.isVisible == true else { return }
        let point = NSEvent.mouseLocation
        if state.expanded {
            if containsTopEdge(expandedFrame, point: point) {
                closeWork?.cancel()
                closeWork = nil
            } else if closeWork == nil {
                let work = DispatchWorkItem { [weak self] in
                    guard let self else { return }
                    self.closeWork = nil
                    if !self.containsTopEdge(self.expandedFrame, point: NSEvent.mouseLocation) {
                        self.setExpanded(false)
                    }
                }
                closeWork = work
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.closeDelay, execute: work)
            }
        } else if containsTopEdge(compactFrame, point: point) {
            closeWork?.cancel()
            closeWork = nil
            guard expandWork == nil, canExpand() else { return }
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.expandWork = nil
                if self.containsTopEdge(self.compactFrame, point: NSEvent.mouseLocation), self.canExpand() {
                    self.setExpanded(true)
                }
            }
            expandWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.hoverDelay, execute: work)
        } else {
            expandWork?.cancel()
            expandWork = nil
        }
    }

    private func collapseNow() {
        expandWork?.cancel()
        expandWork = nil
        closeWork?.cancel()
        closeWork = nil
        collapseWork?.cancel()
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            state.expanded = false
            state.windowExpanded = false
        }
        syncDetailedMemory(expanded: false)
        panel?.setFrame(compactFrame, display: true)
        panel?.contentView?.layoutSubtreeIfNeeded()
    }

    private func setWindow(expanded: Bool) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            state.windowExpanded = expanded
        }
        panel?.setFrame(expanded ? expandedFrame : compactFrame, display: true)
        panel?.contentView?.layoutSubtreeIfNeeded()
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero,
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false

        let host = NotchHostingView(rootView: NotchView(store: store, memory: memory, state: state))
        host.sizingOptions = []
        host.onClick = { [weak self, weak host] in
            guard let self, let host else { return }
            let wasExpanded = self.state.expanded || self.state.windowExpanded
            self.collapseNow()
            if wasExpanded {
                // Deixa o painel concluir o encolhimento antes de ancorar o popover.
                DispatchQueue.main.async { [weak self, weak host] in
                    guard let self, let host else { return }
                    self.onClick(host)
                }
            } else {
                self.onClick(host)
            }
        }
        host.onMenu = { [weak self, weak host] in
            guard let self, let host else { return }
            self.collapseNow()
            DispatchQueue.main.async { [weak self, weak host] in
                guard let self, let host else { return }
                self.onMenu(host)
            }
        }
        panel.contentView = host
        return panel
    }

    private func setExpanded(_ expanded: Bool) {
        guard expanded != state.expanded, panel != nil else { return }
        collapseWork?.cancel()
        if expanded {
            syncDetailedMemory(expanded: true)
            setWindow(expanded: true)
            withAnimation(Self.spring) { state.expanded = true }
        } else {
            syncDetailedMemory(expanded: false)
            withAnimation(Self.spring) { state.expanded = false }
            let work = DispatchWorkItem { [weak self] in
                guard let self, !self.state.expanded else { return }
                self.setWindow(expanded: false)
            }
            collapseWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: work)
        }
    }

    private func syncDetailedMemory(expanded: Bool) {
        let shouldBeDetailed = expanded && Preferences.showMemoryInNotch
        if shouldBeDetailed && !detailedMemoryActive {
            detailedMemoryActive = true
            memory.beginDetailedView()
        } else if !shouldBeDetailed && detailedMemoryActive {
            detailedMemoryActive = false
            memory.endDetailedView()
        }
    }

    private static var spring: Animation? {
        Preferences.reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.80)
    }
}

/// Estado compartilhado entre o AppKit (hover, geometria) e a view.
@MainActor
final class NotchState: ObservableObject {
    @Published var expanded = false
    @Published var windowExpanded = false
    @Published var showMemory = false
    @Published var showAntigravity = false
    @Published var expandedWidth: CGFloat = NotchOverlay.singleExpandedWidth
    @Published var expandedHeight: CGFloat = NotchOverlay.baseExpandedHeight
    var notchWidth: CGFloat = 180
    var notchHeight: CGFloat = 32

    var leftEarWidth: CGFloat { showMemory ? NotchOverlay.leftEarWidth : 0 }
}

private final class NotchHostingView: NSHostingView<NotchView> {
    var onClick: (() -> Void)?
    var onMenu: (() -> Void)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseUp(with event: NSEvent) {
        event.modifierFlags.contains(.control) ? onMenu?() : onClick?()
    }

    override func rightMouseUp(with event: NSEvent) { onMenu?() }
}

/// Retângulo colado no topo da tela: cantos de cima retos, de baixo
/// arredondados, com o raio animável para crescer junto com o card.
private struct NotchShape: Shape {
    var radius: CGFloat
    var animatableData: CGFloat {
        get { radius }
        set { radius = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let r = min(radius, rect.height / 2, rect.width / 2)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - r, y: rect.maxY),
                          control: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - r),
                          control: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct NotchView: View {
    @ObservedObject var store: UsageStore
    @ObservedObject var memory: MemoryMonitor
    @ObservedObject var state: NotchState

    private var isStale: Bool { store.usageError != nil }
    private var claudeTint: Color { isStale ? .gray : .claudeOrange }
    private var antigravityTint: Color { store.antigravityError != nil ? .gray : .antigravityMint }
    private var memoryTint: Color { memory.snapshot == nil ? .gray : .memoryAmber }

    private var session: UsageWindow? { store.usage?.session }
    private var weekly: UsageWindow? {
        store.usage?.fiveHour == nil ? nil : store.usage?.sevenDay
    }
    private var agySession: UsageWindow? { store.antigravity?.primarySession }
    private var agyWeekly: UsageWindow? {
        store.antigravity?.groups.compactMap(\.weekly).max(by: { $0.utilization < $1.utilization })
    }

    private func percent(_ window: UsageWindow?) -> String {
        window.map { "\(Int($0.utilization.rounded()))%" } ?? "–"
    }

    private var memoryPercent: String {
        memory.snapshot.map { "\($0.percent)%" } ?? "–"
    }

    private var width: CGFloat {
        state.expanded ? state.expandedWidth
            : state.leftEarWidth + state.notchWidth + NotchOverlay.earWidth
    }

    private var offsetX: CGFloat {
        state.expanded || !state.windowExpanded ? 0 : (NotchOverlay.earWidth - state.leftEarWidth) / 2
    }

    private var height: CGFloat {
        state.notchHeight + (state.expanded ? state.expandedHeight : 0)
    }

    var body: some View {
        let shape = NotchShape(radius: state.expanded ? 26 : 10)
        VStack(spacing: 0) {
            ears.frame(height: state.notchHeight)
            if state.expanded {
                details
                    .padding(.horizontal, 20)
                    .padding(.top, 6)
                    .padding(.bottom, 14)
                    .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .top)))
            }
        }
        .frame(width: width, height: height, alignment: .top)
        .background(
            ZStack {
                Color.black
                if state.expanded {
                    DotMatrixBackground(opacity: 0.08)
                }
            }
            .clipShape(shape)
        )
        .overlay(
            shape.stroke(Color.white.opacity(state.expanded ? 0.09 : 0), lineWidth: 1)
        )
        .offset(x: offsetX)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    // MARK: Compacto

    private var ears: some View {
        let sideSpace = state.expanded ? (state.expandedWidth - state.notchWidth) / 2 : state.leftEarWidth
        let leadingPad = max(0, sideSpace - state.leftEarWidth)
        return HStack(spacing: 0) {
            Color.clear.frame(width: leadingPad)
            if state.showMemory {
                HStack(spacing: 5) {
                    Image(systemName: "memorychip")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(memoryTint)
                    Text(memoryPercent)
                        .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundColor(memoryTint)
                        .lineLimit(1)
                        .fixedSize()
                        .opacity(state.expanded ? 0 : 1)
                }
                .padding(.trailing, 8)
                .frame(width: NotchOverlay.leftEarWidth, alignment: .trailing)
            }
            Color.clear.frame(width: state.notchWidth)
            HStack(spacing: 7) {
                ClaudeMascot(color: claudeTint, animated: state.expanded)
                Text(percent(session))
                    .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundColor(claudeTint)
                    .lineLimit(1)
                    .fixedSize()
                    .opacity(state.expanded ? 0 : 1)
            }
            .padding(.leading, 8)
            .frame(width: NotchOverlay.earWidth, alignment: .leading)
            Spacer(minLength: 0)
        }
    }

    // MARK: Expandido (Anéis estilo Halo + Barra tátil de RAM)

    private var details: some View {
        VStack(alignment: .leading, spacing: 10) {
            if state.showAntigravity {
                dualGauges
            } else {
                singleGauge
            }

            if state.showMemory, let snapshot = memory.snapshot {
                memoryPill(snapshot)
            }
        }
    }

    private var dualGauges: some View {
        HStack(spacing: 14) {
            gaugeColumn(
                title: "Claude",
                window: session,
                weekly: weekly,
                color: claudeTint
            ) {
                ClaudeMascot(color: .white, pixel: 1.05)
            }

            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(width: 1, height: 56)

            gaugeColumn(
                title: "Antigravity",
                window: agySession,
                weekly: agyWeekly,
                color: antigravityTint
            ) {
                AntigravityIcon(color: .white, size: 16)
            }
        }
    }

    private var singleGauge: some View {
        HStack(spacing: 14) {
            HStack(spacing: 12) {
                CircularRingGauge(fraction: session?.fraction ?? 0,
                                  color: claudeTint,
                                  size: 48,
                                  lineWidth: 3.6) {
                    ClaudeMascot(color: .white, pixel: 1.1)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Claude")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white.opacity(0.58))
                    Text(percent(session))
                        .font(.system(size: 24, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundColor(.white)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            // Sub-card rebaixado para ETA e semanal (inspirado na referência)
            VStack(alignment: .leading, spacing: 5) {
                if let resetsAt = session?.resetsAt {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text(L("Resets in %@", Formatters.countdown(to: resetsAt, now: context.date)))
                            .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                            .foregroundColor(claudeTint)
                            .lineLimit(1)
                    }
                } else {
                    Text(L("5-hour window"))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.55))
                }

                if let weekly {
                    HStack(spacing: 6) {
                        Text(L("Weekly"))
                            .font(.system(size: 10))
                            .foregroundColor(.white.opacity(0.5))
                        TactileProgressBar(fraction: weekly.fraction, color: claudeTint, height: 4)
                            .frame(width: 58)
                        Text(percent(weekly))
                            .font(.system(size: 10, weight: .semibold).monospacedDigit())
                            .foregroundColor(.white.opacity(0.85))
                    }
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .background(Color.obsidianInset, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .stroke(Color.obsidianBorder, lineWidth: 0.75)
            )
        }
    }

    private func gaugeColumn<Icon: View>(
        title: String,
        window: UsageWindow?,
        weekly: UsageWindow?,
        color: Color,
        @ViewBuilder icon: @escaping () -> Icon
    ) -> some View {
        HStack(spacing: 11) {
            CircularRingGauge(fraction: window?.fraction ?? 0,
                              color: color,
                              size: 46,
                              lineWidth: 3.4,
                              icon: icon)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.58))
                    .lineLimit(1)

                Text(percent(window))
                    .font(.system(size: 21, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundColor(.white)
                    .lineLimit(1)

                if let resetsAt = window?.resetsAt {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text("5h · \(Formatters.countdown(to: resetsAt, now: context.date))")
                            .font(.system(size: 9.5).monospacedDigit())
                            .foregroundColor(.white.opacity(0.48))
                            .lineLimit(1)
                    }
                } else {
                    Text(L("5-hour window"))
                        .font(.system(size: 9.5))
                        .foregroundColor(.white.opacity(0.42))
                        .lineLimit(1)
                }

                if let weekly {
                    Text("\(L("Weekly")) \(percent(weekly))")
                        .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                        .foregroundColor(.white.opacity(0.58))
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Faixa de hardware no rodapé do notch expandido (CPU, RAM e Bateria).
    private func memoryPill(_ snapshot: MemorySnapshot) -> some View {
        HStack(spacing: 8) {
            if let cpu = memory.cpu {
                HStack(spacing: 4) {
                    Image(systemName: "cpu")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(.cpuSky)
                    Text("\(cpu.percent)%")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundColor(.white.opacity(0.9))
                }
                .padding(.horizontal, 8)
                .frame(height: 20)
                .background(Color.white.opacity(0.07), in: Capsule())
                .overlay(Capsule().stroke(Color.obsidianBorder, lineWidth: 0.75))
            }

            GeometryReader { proxy in
                let pillHeight: CGFloat = 20
                let fillWidth = max(28, proxy.size.width * snapshot.fraction)
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.07))
                        .overlay(
                            Capsule().stroke(Color.obsidianBorder, lineWidth: 0.75)
                        )

                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [Color.memoryAmber.opacity(0.75), Color.memoryAmber],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .overlay(
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [Color.white.opacity(0.30), .clear],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                        )
                        .frame(width: fillWidth, height: pillHeight)
                        .shadow(color: Color.memoryAmber.opacity(0.35), radius: 6, x: 0, y: 1)
                        .overlay(alignment: .trailing) {
                            Image(systemName: "memorychip")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.black.opacity(0.78))
                                .padding(.trailing, 7)
                        }

                    HStack {
                        Spacer()
                        Text(snapshot.summary)
                            .font(.system(size: 10.5, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundColor(.white.opacity(0.92))
                            .shadow(color: .black.opacity(0.7), radius: 2, x: 0, y: 1)
                            .padding(.trailing, 10)
                    }
                }
            }
            .frame(height: 20)
            .animation(Preferences.reduceMotion ? nil : .easeOut(duration: 0.45), value: snapshot.fraction)

            if let battery = memory.battery {
                let batteryColor: Color = battery.isCharging ? .antigravityMint
                    : (battery.percent <= 20 ? .red : .memoryAmber)
                HStack(spacing: 4) {
                    Image(systemName: battery.symbolName)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(batteryColor)
                    Text("\(battery.percent)%")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundColor(.white.opacity(0.9))
                }
                .padding(.horizontal, 8)
                .frame(height: 20)
                .background(Color.white.opacity(0.07), in: Capsule())
                .overlay(Capsule().stroke(Color.obsidianBorder, lineWidth: 0.75))
            }
        }
    }
}
