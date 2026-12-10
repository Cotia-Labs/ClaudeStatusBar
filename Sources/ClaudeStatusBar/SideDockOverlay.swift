import AppKit
import SwiftUI

/// Item exibido no dock lateral direito.
enum SideDockItem: String, Identifiable, Equatable {
    case claude
    case antigravity
    case memory

    var id: String { rawValue }
}

/// Dock lateral direito estilo Dynamic Edge: faixa preta fundida à borda direita
/// da tela com curvas côncavas suaves, anéis circulares por serviço e card
/// flutuante com ponteiro ao passar o mouse em cada anel.
///
/// Usa dois `NSPanel` independentes (`railPanel` fixo + `calloutPanel` flutuante)
/// para que a faixa colada na borda da tela nunca redimensione nem pule de lugar
/// durante o hover ou clique.
@MainActor
final class SideDockOverlay {
    static let railWidth: CGFloat = 58
    static let flare: CGFloat = 20
    static let cornerRadius: CGFloat = 22
    static let itemHeight: CGFloat = 62
    static let railVerticalPadding: CGFloat = 12
    static let gearAreaHeight: CGFloat = 20
    static let calloutWidth: CGFloat = 264
    static let pointerWidth: CGFloat = 8
    static let calloutGap: CGFloat = 4
    static let calloutShadowPad: CGFloat = 18
    private static let hoverDelay: TimeInterval = 0.12
    private static let closeDelay: TimeInterval = 0.20

    private let store: UsageStore
    private let memory: MemoryMonitor
    private let onClick: (NSView) -> Void
    private let onMenu: (NSView) -> Void
    var onVisibilityChange: ((Bool) -> Void)?
    var canExpand: () -> Bool = { true }

    private(set) var isShowing = false
    private let state = SideDockState()
    private var railPanel: NSPanel?
    private var calloutPanel: NSPanel?
    private var activeScreen: NSScreen?
    private var railFrame = NSRect.zero
    private var railHitFrame = NSRect.zero
    private var calloutFrame = NSRect.zero
    private var hoverWork: DispatchWorkItem?
    private var closeWork: DispatchWorkItem?
    private var hideCalloutWork: DispatchWorkItem?
    private var screenObserver: NSObjectProtocol?
    private var mouseMonitors: [Any] = []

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

    /// Mostra ou esconde conforme `Preferences.displayMode`.
    func apply() {
        guard Preferences.displayMode == .sideDock,
              let screen = NSScreen.main ?? NSScreen.screens.first else {
            isShowing = false
            hideCalloutNow()
            railPanel?.orderOut(nil)
            onVisibilityChange?(false)
            return
        }

        let items = activeItems()
        state.items = items

        let railHeight = Self.flare * 2
            + Self.railVerticalPadding * 2
            + CGFloat(items.count) * Self.itemHeight
        let railWindowHeight = railHeight + Self.gearAreaHeight
        let calloutWindowHeight = max(railWindowHeight + 40, 300)

        state.railHeight = railHeight
        state.calloutWindowHeight = calloutWindowHeight
        activeScreen = screen

        // Usa a posição vertical salva pelo usuário (ou o terço superior direito por padrão).
        let visible = screen.visibleFrame
        let minY = visible.minY + 16
        let maxY = max(minY, visible.maxY - railWindowHeight - 16)
        let clampedY: CGFloat
        if let saved = Preferences.sideDockYFraction {
            clampedY = minY + CGFloat(min(max(saved, 0), 1)) * (maxY - minY)
        } else {
            let centerY = visible.maxY - min(visible.height * 0.36, railWindowHeight / 2 + 110)
            clampedY = max(minY, min(centerY - railWindowHeight / 2, maxY))
        }
        let rightEdge = screen.frame.maxX

        updateGeometry(originY: clampedY,
                       rightEdge: rightEdge,
                       visible: visible,
                       railHeight: railHeight,
                       railWindowHeight: railWindowHeight,
                       calloutWindowHeight: calloutWindowHeight)

        railPanel = railPanel ?? makeRailPanel()
        calloutPanel = calloutPanel ?? makeCalloutPanel()

        railPanel?.setFrame(railFrame, display: true)
        calloutPanel?.setFrame(calloutFrame, display: true)
        railPanel?.orderFrontRegardless()
        isShowing = true
        onVisibilityChange?(true)
        watchMouse()
    }

    private func updateGeometry(originY: CGFloat,
                                rightEdge: CGFloat,
                                visible: NSRect,
                                railHeight: CGFloat,
                                railWindowHeight: CGFloat,
                                calloutWindowHeight: CGFloat) {
        // O railPanel tem tamanho fixo — nunca redimensiona no hover!
        railFrame = NSRect(x: rightEdge - Self.railWidth,
                           y: originY,
                           width: Self.railWidth,
                           height: railWindowHeight)
        railHitFrame = NSRect(x: rightEdge - Self.railWidth,
                              y: originY + Self.gearAreaHeight,
                              width: Self.railWidth,
                              height: railHeight)

        // O calloutPanel fica imediatamente à esquerda do railPanel, alinhado pelo topo.
        let calloutWindowWidth = Self.calloutShadowPad + Self.calloutWidth + Self.pointerWidth + Self.calloutGap
        let railTopY = railFrame.maxY
        let calloutY = max(visible.minY + 12,
                           min(railTopY - calloutWindowHeight + 20, visible.maxY - calloutWindowHeight - 8))
        calloutFrame = NSRect(x: railFrame.minX - calloutWindowWidth,
                              y: calloutY,
                              width: calloutWindowWidth,
                              height: calloutWindowHeight)
        state.railTopInCallout = calloutFrame.maxY - railTopY
    }

    /// Move o dock verticalmente ao arrastar a alça inferior e persiste ao soltar.
    private func moveVertically(to proposedY: CGFloat, persist: Bool) {
        guard let screen = activeScreen ?? NSScreen.main ?? NSScreen.screens.first else { return }
        let visible = screen.visibleFrame
        let minY = visible.minY + 16
        let maxY = max(minY, visible.maxY - railFrame.height - 16)
        let clampedY = max(minY, min(proposedY, maxY))

        updateGeometry(originY: clampedY,
                       rightEdge: screen.frame.maxX,
                       visible: visible,
                       railHeight: state.railHeight,
                       railWindowHeight: railFrame.height,
                       calloutWindowHeight: state.calloutWindowHeight)

        railPanel?.setFrameOrigin(railFrame.origin)
        calloutPanel?.setFrameOrigin(calloutFrame.origin)

        if persist {
            let span = maxY - minY
            Preferences.sideDockYFraction = span > 0 ? Double((clampedY - minY) / span) : 0.5
        }
    }

    private func activeItems() -> [SideDockItem] {
        var list: [SideDockItem] = [.claude]
        if Preferences.showAntigravity { list.append(.antigravity) }
        if Preferences.showMemoryInNotch { list.append(.memory) }
        return list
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

    /// Tolerância na borda direita física (`x <= maxX + 8`) porque `NSRect.contains`
    /// usa intervalo aberto (`x < maxX`) e disparava saída ao encostar na borda.
    private func containsRightEdge(_ rect: NSRect, point: NSPoint) -> Bool {
        point.x >= rect.minX - 2 && point.x <= rect.maxX + 8
            && point.y >= rect.minY - 2 && point.y <= rect.maxY + 2
    }

    private func isInsideCallout(_ point: NSPoint) -> Bool {
        guard state.calloutVisible, calloutPanel?.isVisible == true else { return false }
        let hitRect = NSRect(x: calloutFrame.minX + Self.calloutShadowPad - 4,
                             y: calloutFrame.minY,
                             width: Self.calloutWidth + Self.pointerWidth + Self.calloutGap + 8,
                             height: calloutFrame.height)
        return hitRect.contains(point)
    }

    private func mouseMoved() {
        guard railPanel?.isVisible == true, !state.isDragging else { return }
        let point = NSEvent.mouseLocation
        let inRail = containsRightEdge(railHitFrame, point: point)
        let inRailWindow = containsRightEdge(railFrame, point: point)

        if inRail {
            closeWork?.cancel()
            closeWork = nil
            setDockHovered(true)
            let localY = railFrame.maxY - point.y
            if let hit = itemAt(localY: localY), canExpand() {
                scheduleHover(hit)
            }
            return
        }

        // Área da engrenagem abaixo do rail: mantém a engrenagem visível e clicável.
        if inRailWindow {
            closeWork?.cancel()
            closeWork = nil
            hoverWork?.cancel()
            hoverWork = nil
            setDockHovered(true)
            if state.calloutVisible { hideCallout() }
            return
        }

        // Cursor dentro do card flutuante aberto: mantém aberto.
        if isInsideCallout(point) {
            closeWork?.cancel()
            closeWork = nil
            return
        }

        hoverWork?.cancel()
        hoverWork = nil
        guard state.dockHovered || state.calloutVisible, closeWork == nil else { return }

        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.closeWork = nil
            let now = NSEvent.mouseLocation
            if !self.containsRightEdge(self.railFrame, point: now) && !self.isInsideCallout(now) {
                self.setDockHovered(false)
                self.hideCallout()
            }
        }
        closeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.closeDelay, execute: work)
    }

    private func itemAt(localY: CGFloat) -> SideDockItem? {
        let startY = Self.flare + Self.railVerticalPadding
        for (index, item) in state.items.enumerated() {
            let top = startY + CGFloat(index) * Self.itemHeight
            if localY >= top && localY <= top + Self.itemHeight {
                return item
            }
        }
        return nil
    }

    private func scheduleHover(_ item: SideDockItem) {
        if state.calloutVisible && state.activeItem == item { return }
        hoverWork?.cancel()
        // Já com callout visível, troca imediatamente para o novo item.
        if state.calloutVisible {
            showCallout(item)
            return
        }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.hoverWork = nil
            let point = NSEvent.mouseLocation
            guard self.containsRightEdge(self.railHitFrame, point: point), self.canExpand() else { return }
            let localY = self.railFrame.maxY - point.y
            if let hit = self.itemAt(localY: localY) {
                self.showCallout(hit)
            }
        }
        hoverWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.hoverDelay, execute: work)
    }

    private func setDockHovered(_ hovered: Bool) {
        guard hovered != state.dockHovered else { return }
        withAnimation(Self.spring) { state.dockHovered = hovered }
    }

    private func showCallout(_ item: SideDockItem) {
        hideCalloutWork?.cancel()
        hideCalloutWork = nil
        let alreadyOpen = state.calloutVisible

        if !alreadyOpen {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                state.activeItem = item
            }
            calloutPanel?.setFrame(calloutFrame, display: false)
            calloutPanel?.orderFrontRegardless()
            withAnimation(Self.spring) {
                state.calloutVisible = true
            }
        } else {
            withAnimation(Self.switchAnimation) {
                state.activeItem = item
            }
        }
    }

    private func hideCallout() {
        guard state.calloutVisible else { return }
        hideCalloutWork?.cancel()
        withAnimation(Self.exitAnimation) {
            state.calloutVisible = false
        }
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.state.calloutVisible else { return }
            self.calloutPanel?.orderOut(nil)
        }
        hideCalloutWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22, execute: work)
    }

    private func hideCalloutNow() {
        hoverWork?.cancel()
        hoverWork = nil
        closeWork?.cancel()
        closeWork = nil
        hideCalloutWork?.cancel()
        hideCalloutWork = nil
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            state.calloutVisible = false
            state.dockHovered = false
        }
        calloutPanel?.orderOut(nil)
    }

    private func makeRailPanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero,
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false

        let host = SideDockRailHostingView(
            rootView: SideDockRailView(store: store, memory: memory, state: state)
        )
        host.railHeight = { [weak self] in self?.state.railHeight ?? 200 }
        host.onClick = { [weak self, weak host] in
            guard let self, let host else { return }
            self.hideCalloutNow()
            self.onClick(host)
        }
        host.onMenu = { [weak self, weak host] in
            guard let self, let host else { return }
            self.hideCalloutNow()
            self.onMenu(host)
        }
        host.onDragStart = { [weak self] in
            guard let self else { return }
            self.hideCalloutNow()
            self.state.isDragging = true
        }
        host.onDrag = { [weak self] newY in
            self?.moveVertically(to: newY, persist: false)
        }
        host.onDragEnd = { [weak self] finalY in
            guard let self else { return }
            self.state.isDragging = false
            self.moveVertically(to: finalY, persist: true)
        }
        panel.contentView = host
        return panel
    }

    private func makeCalloutPanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero,
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false

        let host = SideDockCalloutHostingView(
            rootView: SideDockCalloutView(store: store, memory: memory, state: state)
        )
        host.onClick = { [weak self] in
            guard let self, let railHost = self.railPanel?.contentView else { return }
            self.hideCalloutNow()
            self.onClick(railHost)
        }
        host.onMenu = { [weak self] in
            guard let self, let railHost = self.railPanel?.contentView else { return }
            self.hideCalloutNow()
            self.onMenu(railHost)
        }
        panel.contentView = host
        return panel
    }

    private static var spring: Animation? {
        Preferences.reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.84)
    }

    private static var switchAnimation: Animation? {
        Preferences.reduceMotion ? nil : .easeOut(duration: 0.16)
    }

    private static var exitAnimation: Animation? {
        Preferences.reduceMotion ? nil : .easeOut(duration: 0.18)
    }
}

@MainActor
private final class SideDockState: ObservableObject {
    @Published var items: [SideDockItem] = [.claude]
    @Published var activeItem: SideDockItem = .claude
    @Published var calloutVisible = false
    @Published var dockHovered = false
    @Published var isDragging = false
    @Published var railHeight: CGFloat = 200
    @Published var calloutWindowHeight: CGFloat = 300
    @Published var railTopInCallout: CGFloat = 20
}

private final class SideDockRailHostingView: NSHostingView<SideDockRailView> {
    var railHeight: () -> CGFloat = { 200 }
    var onClick: (() -> Void)?
    var onMenu: (() -> Void)?
    var onDragStart: (() -> Void)?
    var onDrag: ((CGFloat) -> Void)?
    var onDragEnd: ((CGFloat) -> Void)?

    private var dragStartMouseY: CGFloat = 0
    private var dragStartOriginY: CGFloat = 0
    private var startedInHandle = false
    private var didDrag = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        let local = convert(event.locationInWindow, from: nil)
        let yFromTop = isFlipped ? local.y : bounds.height - local.y
        startedInHandle = yFromTop >= railHeight() - SideDockOverlay.flare
        dragStartMouseY = NSEvent.mouseLocation.y
        dragStartOriginY = window?.frame.origin.y ?? 0
        didDrag = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard startedInHandle else { return }
        let deltaY = NSEvent.mouseLocation.y - dragStartMouseY
        if !didDrag {
            guard abs(deltaY) > 3 else { return }
            didDrag = true
            NSCursor.closedHand.push()
            onDragStart?()
        }
        onDrag?(dragStartOriginY + deltaY)
    }

    override func mouseUp(with event: NSEvent) {
        if didDrag {
            NSCursor.pop()
            didDrag = false
            let finalY = window?.frame.origin.y ?? dragStartOriginY
            onDragEnd?(finalY)
            return
        }
        if startedInHandle || event.modifierFlags.contains(.control) {
            onMenu?()
        } else {
            onClick?()
        }
    }

    override func rightMouseUp(with event: NSEvent) { onMenu?() }
}

private final class SideDockCalloutHostingView: NSHostingView<SideDockCalloutView> {
    var onClick: (() -> Void)?
    var onMenu: (() -> Void)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseUp(with event: NSEvent) {
        event.modifierFlags.contains(.control) ? onMenu?() : onClick?()
    }

    override func rightMouseUp(with event: NSEvent) { onMenu?() }
}

// MARK: - Forma côncava da borda lateral direita

private struct SideDockShape: Shape {
    var flare: CGFloat
    var cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        let f = min(flare, rect.height / 4)
        let r = min(cornerRadius, rect.width - f, (rect.height - 2 * f) / 2)

        var path = Path()
        // Curva côncava superior (arco circular verdadeiro centrado em (maxX - f, minY))
        path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addArc(center: CGPoint(x: rect.maxX - f, y: rect.minY),
                    radius: f,
                    startAngle: .degrees(0),
                    endAngle: .degrees(90),
                    clockwise: false)
        // Canto superior esquerdo
        path.addLine(to: CGPoint(x: rect.minX + r, y: rect.minY + f))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.minY + f + r),
                          control: CGPoint(x: rect.minX, y: rect.minY + f))
        // Lateral esquerda
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - f - r))
        // Canto inferior esquerdo
        path.addQuadCurve(to: CGPoint(x: rect.minX + r, y: rect.maxY - f),
                          control: CGPoint(x: rect.minX, y: rect.maxY - f))
        // Curva côncava inferior (arco circular verdadeiro centrado em (maxX - f, maxY))
        path.addLine(to: CGPoint(x: rect.maxX - f, y: rect.maxY - f))
        path.addArc(center: CGPoint(x: rect.maxX - f, y: rect.maxY),
                    radius: f,
                    startAngle: .degrees(-90),
                    endAngle: .degrees(0),
                    clockwise: false)
        path.closeSubpath()
        return path
    }
}

/// Arco concêntrico à curva côncava inferior do rail, sempre paralelo a ela.
private struct ConcentricHandleArc: Shape {
    var flare: CGFloat
    var inset: CGFloat = 6.5

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.maxX - flare, y: rect.maxY)
        let radius = max(4, flare - inset)
        var path = Path()
        path.addArc(center: center,
                    radius: radius,
                    startAngle: .degrees(-82),
                    endAngle: .degrees(-8),
                    clockwise: false)
        return path
    }
}

private struct RightPointerTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

// MARK: - View fixa do Rail (nunca redimensiona)

private struct SideDockRailView: View {
    @ObservedObject var store: UsageStore
    @ObservedObject var memory: MemoryMonitor
    @ObservedObject var state: SideDockState

    var body: some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                ForEach(state.items) { item in
                    ringSlot(for: item)
                        .frame(width: SideDockOverlay.railWidth, height: SideDockOverlay.itemHeight)
                }
            }
            .padding(.vertical, SideDockOverlay.flare + SideDockOverlay.railVerticalPadding)
            .frame(width: SideDockOverlay.railWidth, height: state.railHeight)
            .background(
                SideDockShape(flare: SideDockOverlay.flare, cornerRadius: SideDockOverlay.cornerRadius)
                    .fill(Color.black)
            )
            .overlay(concentricIdleArc)

            gearCircle
                .position(x: SideDockOverlay.railWidth - SideDockOverlay.flare - 1,
                          y: state.railHeight + 1)
        }
        .frame(width: SideDockOverlay.railWidth,
               height: state.railHeight + SideDockOverlay.gearAreaHeight,
               alignment: .top)
    }

    @ViewBuilder
    private func ringSlot(for item: SideDockItem) -> some View {
        let isActive = state.calloutVisible && state.activeItem == item
        VStack(spacing: 4) {
            switch item {
            case .claude:
                let fraction = store.usage?.session?.fraction ?? 0
                let color: Color = store.usageError != nil ? .gray : .claudeOrange
                CircularRingGauge(fraction: fraction, color: color, size: 36, lineWidth: 3) {
                    ClaudeMascot(color: .white, pixel: 0.95)
                }
                Text(percentText(store.usage?.session))
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundColor(.white.opacity(0.9))

            case .antigravity:
                let window = store.antigravity?.primarySession
                let color: Color = store.antigravityError != nil ? .gray : .antigravityMint
                CircularRingGauge(fraction: window?.fraction ?? 0, color: color, size: 36, lineWidth: 3) {
                    AntigravityIcon(color: .white, size: 14)
                }
                Text(percentText(window))
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundColor(.white.opacity(0.9))

            case .memory:
                let snapshot = memory.snapshot
                CircularRingGauge(fraction: snapshot?.fraction ?? 0, color: .memoryAmber, size: 36, lineWidth: 3) {
                    Image(systemName: "memorychip")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white)
                }
                Text(snapshot.map { "\($0.percent)%" } ?? "–")
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundColor(.white.opacity(0.9))
            }
        }
        .scaleEffect(isActive ? 1.07 : 1.0)
        .animation(Preferences.reduceMotion ? nil : .easeOut(duration: 0.16), value: isActive)
    }

    /// Linha curva perfeitamente concêntrica à curva inferior do rail (visível em repouso).
    private var concentricIdleArc: some View {
        let showCircle = state.dockHovered || state.isDragging
        return ZStack {
            ConcentricHandleArc(flare: SideDockOverlay.flare, inset: 6.5)
                .stroke(Color.black.opacity(0.9), style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
            ConcentricHandleArc(flare: SideDockOverlay.flare, inset: 6.5)
                .stroke(Color.white.opacity(0.32), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
        }
        .opacity(showCircle ? 0 : 1)
    }

    /// Botão circular encaixado na curva inferior ao passar o mouse ou arrastar.
    private var gearCircle: some View {
        let showCircle = state.dockHovered || state.isDragging
        return Circle()
            .fill(Color.black)
            .frame(width: 26, height: 26)
            .overlay(Circle().stroke(Color.white.opacity(state.isDragging ? 0.35 : 0.14), lineWidth: 0.75))
            .overlay(
                Image(systemName: state.isDragging ? "arrow.up.and.down" : "gearshape")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.92))
            )
            .scaleEffect(showCircle ? 1 : 0.55)
            .opacity(showCircle ? 1 : 0)
            .help(L("Drag to move · Click for options"))
    }

    private func percentText(_ window: UsageWindow?) -> String {
        window.map { "\(Int($0.utilization.rounded()))%" } ?? "–"
    }
}

// MARK: - View flutuante do Callout (janela própria)

private struct SideDockCalloutView: View {
    @ObservedObject var store: UsageStore
    @ObservedObject var memory: MemoryMonitor
    @ObservedObject var state: SideDockState

    private var activeCenterY: CGFloat {
        let index = state.items.firstIndex(of: state.activeItem) ?? 0
        return state.railTopInCallout
            + SideDockOverlay.flare
            + SideDockOverlay.railVerticalPadding
            + CGFloat(index) * SideDockOverlay.itemHeight
            + SideDockOverlay.itemHeight / 2
    }

    private var cardTopY: CGFloat {
        max(10, min(activeCenterY - 56, state.calloutWindowHeight - 175))
    }

    private var pointerYInCard: CGFloat {
        max(22, activeCenterY - cardTopY)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 9) {
                switch state.activeItem {
                case .claude:
                    claudeCallout
                case .antigravity:
                    antigravityCallout
                case .memory:
                    memoryCallout
                }
            }
            .padding(13)
            .frame(width: SideDockOverlay.calloutWidth, alignment: .leading)
            .background(
                ZStack {
                    Color.obsidianSurface
                    DotMatrixBackground(opacity: 0.08)
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.obsidianBorder, lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.45), radius: 12, x: -3, y: 5)

            RightPointerTriangle()
                .fill(Color.obsidianSurface)
                .frame(width: SideDockOverlay.pointerWidth, height: 12)
                .offset(x: -1, y: pointerYInCard - 6)
        }
        .padding(.trailing, SideDockOverlay.calloutGap)
        .padding(.top, cardTopY)
        .scaleEffect(state.calloutVisible ? 1.0 : 0.94, anchor: .trailing)
        .offset(x: state.calloutVisible ? 0 : 8)
        .opacity(state.calloutVisible ? 1 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
    }

    @ViewBuilder
    private var claudeCallout: some View {
        HStack(spacing: 7) {
            ClaudeMascot(color: .claudeOrange, pixel: 1.0)
            Text("Claude")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.white)
            Spacer()
            if let email = store.email {
                Text(email)
                    .font(.system(size: 10))
                    .foregroundColor(.white.opacity(0.45))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }

        if let usage = store.usage {
            ForEach(Array(usage.rows.prefix(3).enumerated()), id: \.offset) { _, row in
                calloutBar(title: row.title,
                           window: row.window,
                           color: .claudeOrange)
            }
        } else if let error = store.usageError {
            Text(error)
                .font(.system(size: 11))
                .foregroundColor(.white.opacity(0.6))
        }
    }

    @ViewBuilder
    private var antigravityCallout: some View {
        HStack(spacing: 7) {
            AntigravityIcon(color: .antigravityMint, size: 13)
            Text("Google Antigravity")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.white)
        }

        if let agy = store.antigravity, !agy.rows.isEmpty {
            ForEach(Array(agy.rows.prefix(4).enumerated()), id: \.offset) { _, row in
                calloutBar(title: "\(row.title) · \(row.subtitle)",
                           window: row.window,
                           color: .antigravityMint)
            }
        } else if let error = store.antigravityError {
            Text(error)
                .font(.system(size: 11))
                .foregroundColor(.white.opacity(0.6))
        }
    }

    @ViewBuilder
    private var memoryCallout: some View {
        HStack(spacing: 7) {
            Image(systemName: "memorychip")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.memoryAmber)
            Text(L("Memory"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.white)
            Spacer()
            if let snapshot = memory.snapshot {
                Text(snapshot.summary)
                    .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                    .foregroundColor(.white.opacity(0.75))
            }
        }

        if let snapshot = memory.snapshot {
            TactileProgressBar(fraction: snapshot.fraction, color: .memoryAmber, height: 7)

            HStack(spacing: 12) {
                memoryStat(L("App"), gb: Double(snapshot.appBytes) / 1_073_741_824)
                memoryStat(L("Wired"), gb: Double(snapshot.wiredBytes) / 1_073_741_824)
                memoryStat(L("Compressed"), gb: Double(snapshot.compressedBytes) / 1_073_741_824)
            }
        }
    }

    private func memoryStat(_ label: String, gb: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 9.5))
                .foregroundColor(.white.opacity(0.45))
            Text(String(format: "%.1f GB", gb))
                .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                .foregroundColor(.white.opacity(0.88))
        }
    }

    private func calloutBar(title: String, window: UsageWindow, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(.white.opacity(0.78))
                    .lineLimit(1)
                Spacer(minLength: 6)
                if let resetsAt = window.resetsAt {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        let remaining = resetsAt.timeIntervalSince(context.date)
                        Text(remaining > 0 && remaining < 12 * 3600
                             ? L("Resets in %@", Formatters.countdown(to: resetsAt, now: context.date))
                             : L("Resets %@", Formatters.absolute(from: resetsAt)))
                            .font(.system(size: 9.5).monospacedDigit())
                            .foregroundColor(.white.opacity(0.45))
                    }
                }
            }
            TactileProgressBar(fraction: window.fraction, color: color, height: 5)
            Text(L("%d%% used", Int(window.utilization.rounded())))
                .font(.system(size: 10, weight: .semibold).monospacedDigit())
                .foregroundColor(color)
        }
    }
}
