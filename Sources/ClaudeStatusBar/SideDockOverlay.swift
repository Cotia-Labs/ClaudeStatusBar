import AppKit
import SwiftUI

/// Posição atual do dock de status na tela para interação física com o mascote.
struct SideDockAnchor: Equatable {
    let screen: NSScreen
    let edge: SideDockEdge
    let railRect: NSRect
}

/// Item exibido no dock lateral.
enum SideDockItem: String, Identifiable, Equatable {
    case claude
    case antigravity
    case cpu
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
    static let horizontalRailThickness: CGFloat = 44
    static let horizontalFlare: CGFloat = 16
    static let horizontalCornerRadius: CGFloat = 18
    static let horizontalItemWidth: CGFloat = 78
    static let horizontalPadding: CGFloat = 10
    static let gearAreaWidth: CGFloat = 22
    static let horizontalCalloutHeight: CGFloat = 310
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
    var onAnchorMoved: ((SideDockAnchor?) -> Void)?
    var canExpand: () -> Bool = { true }

    private(set) var isShowing = false
    private let state = SideDockState()
    private var railPanel: NSPanel?
    private var calloutPanel: NSPanel?
    private var activeScreen: NSScreen?
    private var activeEdge: SideDockEdge = Preferences.sideDockEdge
    private var dragOriginScreen: NSScreen?
    private var dragOriginEdge: SideDockEdge?
    private var railFrame = NSRect.zero
    private var railHitFrame = NSRect.zero
    private var calloutFrame = NSRect.zero
    private var hoverWork: DispatchWorkItem?
    private var closeWork: DispatchWorkItem?
    private var hideCalloutWork: DispatchWorkItem?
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

    /// Monitor em que o dock lateral deve aparecer (respeita escolha salva).
    var currentScreen: NSScreen? {
        let screens = NSScreen.screens
        if let saved = Preferences.sideDockScreenName,
           let matched = screens.first(where: { $0.localizedName == saved }) {
            return matched
        }
        if let active = activeScreen, screens.contains(active) {
            return active
        }
        return NSScreen.main ?? screens.first
    }

    /// Borda atual onde o dock está ancorado.
    var currentEdge: SideDockEdge { activeEdge }

    /// Âncora atual do dock visível (ou nil quando oculto).
    var currentAnchor: SideDockAnchor? {
        guard isShowing, let screen = activeScreen else { return nil }
        return SideDockAnchor(screen: screen, edge: activeEdge, railRect: railHitFrame)
    }

    /// Move o dock lateral para uma borda específica (`right`, `left`, `top`, `bottom`).
    func moveToEdge(_ edge: SideDockEdge) {
        let wasHorizontal = activeEdge.isHorizontal
        Preferences.sideDockEdge = edge
        activeEdge = edge
        if edge.isHorizontal && (!wasHorizontal || edge == .top) {
            Preferences.sideDockXFraction = nil
        }
        hideCalloutNow()
        apply()
    }

    /// Move o dock lateral para um monitor específico e persiste a escolha.
    func moveToScreen(_ screen: NSScreen) {
        Preferences.sideDockScreenName = screen.localizedName
        activeScreen = screen
        hideCalloutNow()
        apply()
    }

    /// Alterna o dock lateral para o próximo monitor conectado.
    func moveToNextScreen() {
        let screens = NSScreen.screens
        guard screens.count > 1 else { return }
        let currentIndex = currentScreen.flatMap { screens.firstIndex(of: $0) } ?? 0
        let next = screens[(currentIndex + 1) % screens.count]
        moveToScreen(next)
    }

    /// Mostra ou esconde conforme `Preferences.displayMode`.
    func apply() {
        guard Preferences.displayMode == .sideDock,
              let screen = currentScreen else {
            isShowing = false
            hideCalloutNow()
            stopMouseMonitors()
            railPanel?.orderOut(nil)
            onVisibilityChange?(false)
            onAnchorMoved?(nil)
            return
        }

        let items = activeItems()
        let edge = Preferences.sideDockEdge
        activeScreen = screen
        activeEdge = edge

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            state.items = items
            state.edge = edge
            applyLayout(screen: screen, edge: edge, positionOverride: nil)
        }

        railPanel = railPanel ?? makeRailPanel()
        calloutPanel = calloutPanel ?? makeCalloutPanel()

        railPanel?.setFrame(railFrame, display: true)
        calloutPanel?.setFrame(calloutFrame, display: true)
        railPanel?.orderFrontRegardless()
        isShowing = true
        onVisibilityChange?(true)
        onAnchorMoved?(currentAnchor)
        watchMouse()
    }

    private func railLength(for edge: SideDockEdge, itemCount: Int) -> CGFloat {
        if edge.isHorizontal {
            return Self.horizontalFlare * 2
                + Self.horizontalPadding * 2
                + CGFloat(itemCount) * Self.horizontalItemWidth
        }
        return Self.flare * 2
            + Self.railVerticalPadding * 2
            + CGFloat(itemCount) * Self.itemHeight
    }

    private func applyLayout(screen: NSScreen, edge: SideDockEdge, positionOverride: CGFloat?) {
        let length = railLength(for: edge, itemCount: state.items.count)
        let visible = screen.visibleFrame
        state.railLength = length

        if edge.isHorizontal {
            let railWindowWidth = length + Self.gearAreaWidth
            let railWindowHeight = Self.horizontalRailThickness
            let calloutWindowWidth = max(length + 40, Self.calloutWidth + Self.calloutShadowPad * 2)
            let calloutWindowHeight = Self.horizontalCalloutHeight

            state.calloutWindowWidth = calloutWindowWidth
            state.calloutWindowHeight = calloutWindowHeight

            let minX = visible.minX + 16
            let maxX = max(minX, visible.maxX - railWindowWidth - 16)
            let rawX: CGFloat
            if let override = positionOverride {
                rawX = override
            } else if let saved = Preferences.sideDockXFraction {
                rawX = minX + CGFloat(min(max(saved, 0), 1)) * (maxX - minX)
            } else {
                rawX = screen.frame.midX - length / 2
            }
            let clampedX = max(minX, min(rawX, maxX))
            let railY = edge == .top ? screen.frame.maxY - railWindowHeight : screen.frame.minY

            railFrame = NSRect(x: clampedX, y: railY, width: railWindowWidth, height: railWindowHeight)
            railHitFrame = NSRect(x: clampedX, y: railY, width: length, height: railWindowHeight)

            let calloutX = max(visible.minX + 8,
                               min(railHitFrame.midX - calloutWindowWidth / 2,
                                   visible.maxX - calloutWindowWidth - 8))
            let calloutY = edge == .top
                ? railFrame.minY - calloutWindowHeight
                : railFrame.maxY
            calloutFrame = NSRect(x: calloutX, y: calloutY, width: calloutWindowWidth, height: calloutWindowHeight)
            state.railLeadingInCallout = railHitFrame.minX - calloutFrame.minX
        } else {
            let railWindowWidth = Self.railWidth
            let railWindowHeight = length + Self.gearAreaHeight
            let calloutWindowWidth = Self.calloutShadowPad + Self.calloutWidth + Self.pointerWidth + Self.calloutGap
            let calloutWindowHeight = max(railWindowHeight + 40, 300)

            state.calloutWindowWidth = calloutWindowWidth
            state.calloutWindowHeight = calloutWindowHeight

            let minY = visible.minY + 16
            let maxY = max(minY, visible.maxY - railWindowHeight - 16)
            let rawY: CGFloat
            if let override = positionOverride {
                rawY = override
            } else if let saved = Preferences.sideDockYFraction {
                rawY = minY + CGFloat(min(max(saved, 0), 1)) * (maxY - minY)
            } else {
                let centerY = visible.maxY - min(visible.height * 0.36, railWindowHeight / 2 + 110)
                rawY = centerY - railWindowHeight / 2
            }
            let clampedY = max(minY, min(rawY, maxY))
            let railX = edge == .right ? screen.frame.maxX - railWindowWidth : screen.frame.minX

            railFrame = NSRect(x: railX, y: clampedY, width: railWindowWidth, height: railWindowHeight)
            railHitFrame = NSRect(x: railX, y: clampedY + Self.gearAreaHeight, width: railWindowWidth, height: length)

            let railTopY = railFrame.maxY
            let calloutY = max(visible.minY + 12,
                               min(railTopY - calloutWindowHeight + 20, visible.maxY - calloutWindowHeight - 8))
            let calloutX = edge == .right ? railFrame.minX - calloutWindowWidth : railFrame.maxX
            calloutFrame = NSRect(x: calloutX, y: calloutY, width: calloutWindowWidth, height: calloutWindowHeight)
            state.railTopInCallout = calloutFrame.maxY - railTopY
        }
    }

    private func screen(at point: NSPoint) -> NSScreen? {
        if let exact = NSScreen.screens.first(where: { $0.frame.contains(point) }) {
            return exact
        }
        return NSScreen.screens.min { lhs, rhs in
            squaredDistance(from: point, to: lhs.frame) < squaredDistance(from: point, to: rhs.frame)
        }
    }

    private func squaredDistance(from point: NSPoint, to rect: NSRect) -> CGFloat {
        let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
        let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
        return dx * dx + dy * dy
    }

    private func resolveEdge(for point: NSPoint, on screen: NSScreen, changedScreen: Bool) -> SideDockEdge {
        let frame = screen.frame
        let distances: [(SideDockEdge, CGFloat)] = [
            (.right, abs(frame.maxX - point.x)),
            (.left, abs(point.x - frame.minX)),
            (.top, abs(frame.maxY - point.y)),
            (.bottom, abs(point.y - frame.minY)),
        ]
        guard let nearest = distances.min(by: { $0.1 < $1.1 }) else { return activeEdge }
        if changedScreen { return nearest.0 }
        let currentDistance = distances.first(where: { $0.0 == activeEdge })?.1 ?? 0
        if nearest.0 != activeEdge && (currentDistance > 95 || nearest.1 < 42) {
            return nearest.0
        }
        return activeEdge
    }

    /// Move o dock livremente entre qualquer borda e monitor durante o arraste.
    private func moveDuringDrag(mouseLocation: NSPoint, proposedOrigin: NSPoint, persist: Bool) {
        guard let hoveredScreen = screen(at: mouseLocation) ?? activeScreen ?? currentScreen else { return }
        let changedScreen = hoveredScreen != activeScreen
        let targetEdge = resolveEdge(for: mouseLocation, on: hoveredScreen, changedScreen: changedScreen)
        let edgeChanged = targetEdge != activeEdge

        let length = railLength(for: targetEdge, itemCount: state.items.count)
        let sameOriginAnchor = hoveredScreen == dragOriginScreen && targetEdge == dragOriginEdge
        var proposedAxis: CGFloat
        if sameOriginAnchor {
            proposedAxis = targetEdge.isHorizontal ? proposedOrigin.x : proposedOrigin.y
        } else if targetEdge.isHorizontal {
            proposedAxis = mouseLocation.x - length / 2
        } else {
            let windowHeight = length + Self.gearAreaHeight
            proposedAxis = mouseLocation.y - windowHeight / 2
        }

        // Ímã suave no centro horizontal quando estiver no topo ou na base.
        if targetEdge.isHorizontal {
            let centeredX = hoveredScreen.frame.midX - length / 2
            if abs(proposedAxis - centeredX) < 24 {
                proposedAxis = centeredX
            }
        }

        activeScreen = hoveredScreen
        activeEdge = targetEdge

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            state.edge = targetEdge
            applyLayout(screen: hoveredScreen, edge: targetEdge, positionOverride: proposedAxis)
        }

        if edgeChanged {
            railPanel?.setFrame(railFrame, display: true)
            calloutPanel?.setFrame(calloutFrame, display: false)
        } else {
            railPanel?.setFrameOrigin(railFrame.origin)
            calloutPanel?.setFrameOrigin(calloutFrame.origin)
        }
        onAnchorMoved?(currentAnchor)

        if persist {
            state.dragTargetLabel = nil
            state.isDragging = false
            dragOriginScreen = nil
            dragOriginEdge = nil
            calloutPanel?.orderOut(nil)
            Preferences.sideDockScreenName = hoveredScreen.localizedName
            Preferences.sideDockEdge = targetEdge
            let visible = hoveredScreen.visibleFrame
            if targetEdge.isHorizontal {
                let minX = visible.minX + 16
                let maxX = max(minX, visible.maxX - railFrame.width - 16)
                let centeredX = max(minX, min(hoveredScreen.frame.midX - length / 2, maxX))
                if abs(railFrame.minX - centeredX) < 2 {
                    Preferences.sideDockXFraction = nil
                } else {
                    let span = maxX - minX
                    Preferences.sideDockXFraction = span > 0 ? Double((railFrame.minX - minX) / span) : 0.5
                }
            } else {
                let minY = visible.minY + 16
                let maxY = max(minY, visible.maxY - railFrame.height - 16)
                let span = maxY - minY
                Preferences.sideDockYFraction = span > 0 ? Double((railFrame.minY - minY) / span) : 0.5
            }
            return
        }

        let movedScreen = dragOriginScreen != nil && hoveredScreen != dragOriginScreen
        let movedEdge = dragOriginEdge != nil && targetEdge != dragOriginEdge
        let badge: String?
        if movedScreen && movedEdge {
            badge = L("Drop on %@", "\(hoveredScreen.localizedName) · \(targetEdge.title)")
        } else if movedScreen {
            badge = L("Drop on %@", hoveredScreen.localizedName)
        } else if movedEdge {
            badge = targetEdge.title
        } else {
            badge = nil
        }

        if let badge {
            state.dragTargetLabel = badge
            calloutPanel?.setFrame(calloutFrame, display: false)
            calloutPanel?.orderFrontRegardless()
        } else if state.dragTargetLabel != nil {
            state.dragTargetLabel = nil
            calloutPanel?.orderOut(nil)
        }
    }

    private func activeItems() -> [SideDockItem] {
        var list: [SideDockItem] = [.claude]
        if Preferences.showAntigravity { list.append(.antigravity) }
        if Preferences.showMemoryInNotch {
            list.append(.cpu)
            list.append(.memory)
        }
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

    private func stopMouseMonitors() {
        for monitor in mouseMonitors {
            NSEvent.removeMonitor(monitor)
        }
        mouseMonitors.removeAll()
    }

    /// Tolerância na borda física da tela porque `NSRect.contains` usa intervalo aberto
    /// (`x < maxX`, `y < maxY`) e disparava saída ao encostar o cursor na borda.
    private func containsEdge(_ rect: NSRect, point: NSPoint, edge: SideDockEdge) -> Bool {
        let minX = rect.minX - (edge == .left ? 8 : 2)
        let maxX = rect.maxX + (edge == .right ? 8 : 2)
        let minY = rect.minY - (edge == .bottom ? 8 : 2)
        let maxY = rect.maxY + (edge == .top ? 8 : 2)
        return point.x >= minX && point.x <= maxX && point.y >= minY && point.y <= maxY
    }

    private func isInsideCallout(_ point: NSPoint) -> Bool {
        guard state.calloutVisible, calloutPanel?.isVisible == true else { return false }
        let hitRect: NSRect
        switch activeEdge {
        case .right:
            hitRect = NSRect(x: calloutFrame.minX + Self.calloutShadowPad - 4,
                             y: calloutFrame.minY,
                             width: Self.calloutWidth + Self.pointerWidth + Self.calloutGap + 8,
                             height: calloutFrame.height)
        case .left:
            hitRect = NSRect(x: calloutFrame.minX - 4,
                             y: calloutFrame.minY,
                             width: Self.calloutWidth + Self.pointerWidth + Self.calloutGap + 8,
                             height: calloutFrame.height)
        case .top:
            hitRect = NSRect(x: calloutFrame.minX + Self.calloutShadowPad - 4,
                             y: calloutFrame.minY + 10,
                             width: calloutFrame.width - Self.calloutShadowPad * 2 + 8,
                             height: calloutFrame.height - 6)
        case .bottom:
            hitRect = NSRect(x: calloutFrame.minX + Self.calloutShadowPad - 4,
                             y: calloutFrame.minY - 4,
                             width: calloutFrame.width - Self.calloutShadowPad * 2 + 8,
                             height: calloutFrame.height - 6)
        }
        return hitRect.contains(point)
    }

    private func mouseMoved() {
        guard railPanel?.isVisible == true, !state.isDragging else { return }
        let point = NSEvent.mouseLocation
        let inRail = containsEdge(railHitFrame, point: point, edge: activeEdge)
        let inRailWindow = containsEdge(railFrame, point: point, edge: activeEdge)

        if inRail {
            closeWork?.cancel()
            closeWork = nil
            setDockHovered(true)
            if let hit = itemAt(point: point), canExpand() {
                scheduleHover(hit)
            }
            return
        }

        // Área da engrenagem fora do rail: mantém a engrenagem visível e clicável.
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
            if !self.containsEdge(self.railFrame, point: now, edge: self.activeEdge) && !self.isInsideCallout(now) {
                self.setDockHovered(false)
                self.hideCallout()
            }
        }
        closeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.closeDelay, execute: work)
    }

    private func itemAt(point: NSPoint) -> SideDockItem? {
        if activeEdge.isHorizontal {
            let localX = point.x - railHitFrame.minX
            let startX = Self.horizontalFlare + Self.horizontalPadding
            for (index, item) in state.items.enumerated() {
                let left = startX + CGFloat(index) * Self.horizontalItemWidth
                if localX >= left && localX <= left + Self.horizontalItemWidth {
                    return item
                }
            }
            return nil
        }

        let localY = railFrame.maxY - point.y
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
            guard self.containsEdge(self.railHitFrame, point: point, edge: self.activeEdge), self.canExpand() else { return }
            if let hit = self.itemAt(point: point) {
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
                state.calloutMounted = true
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
        syncDetailedMemory()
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
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                self.state.calloutMounted = false
            }
            self.syncDetailedMemory()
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
            state.calloutMounted = false
            state.dockHovered = false
            state.dragTargetLabel = nil
        }
        calloutPanel?.orderOut(nil)
        syncDetailedMemory()
    }

    private func syncDetailedMemory() {
        let shouldBeDetailed = state.calloutMounted
            && (state.activeItem == .cpu || state.activeItem == .memory)
            && Preferences.showMemoryInNotch
        if shouldBeDetailed && !detailedMemoryActive {
            detailedMemoryActive = true
            memory.beginDetailedView()
        } else if !shouldBeDetailed && detailedMemoryActive {
            detailedMemoryActive = false
            memory.endDetailedView()
        }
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
        host.sizingOptions = []
        host.isInHandle = { [weak self] local, bounds, isFlipped in
            guard let self else { return false }
            if self.activeEdge.isHorizontal {
                return local.x >= self.state.railLength - Self.horizontalFlare
            }
            let yFromTop = isFlipped ? local.y : bounds.height - local.y
            return yFromTop >= self.state.railLength - Self.flare
        }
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
            self.dragOriginScreen = self.activeScreen ?? self.currentScreen
            self.dragOriginEdge = self.activeEdge
            self.state.isDragging = true
        }
        host.onDrag = { [weak self] mouseLocation, proposedOrigin in
            self?.moveDuringDrag(mouseLocation: mouseLocation, proposedOrigin: proposedOrigin, persist: false)
        }
        host.onDragEnd = { [weak self] mouseLocation, proposedOrigin in
            self?.moveDuringDrag(mouseLocation: mouseLocation, proposedOrigin: proposedOrigin, persist: true)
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
        host.sizingOptions = []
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
    @Published var edge: SideDockEdge = .right
    @Published var calloutVisible = false
    @Published var calloutMounted = false
    @Published var dockHovered = false
    @Published var isDragging = false
    @Published var dragTargetLabel: String? = nil
    @Published var railLength: CGFloat = 200
    @Published var calloutWindowWidth: CGFloat = 300
    @Published var calloutWindowHeight: CGFloat = 300
    @Published var railTopInCallout: CGFloat = 20
    @Published var railLeadingInCallout: CGFloat = 20
}

private final class SideDockRailHostingView: NSHostingView<SideDockRailView> {
    var isInHandle: (NSPoint, NSRect, Bool) -> Bool = { _, _, _ in false }
    var onClick: (() -> Void)?
    var onMenu: (() -> Void)?
    var onDragStart: (() -> Void)?
    var onDrag: ((NSPoint, NSPoint) -> Void)?
    var onDragEnd: ((NSPoint, NSPoint) -> Void)?

    private var dragStartMouse = NSPoint.zero
    private var dragStartOrigin = NSPoint.zero
    private var startedInHandle = false
    private var didDrag = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        let local = convert(event.locationInWindow, from: nil)
        startedInHandle = isInHandle(local, bounds, isFlipped)
        dragStartMouse = NSEvent.mouseLocation
        dragStartOrigin = window?.frame.origin ?? .zero
        didDrag = false
    }

    override func mouseDragged(with event: NSEvent) {
        let current = NSEvent.mouseLocation
        let deltaX = current.x - dragStartMouse.x
        let deltaY = current.y - dragStartMouse.y
        if !didDrag {
            let threshold: CGFloat = startedInHandle ? 3 : 6
            guard hypot(deltaX, deltaY) > threshold else { return }
            didDrag = true
            NSCursor.closedHand.push()
            onDragStart?()
        }
        onDrag?(current, NSPoint(x: dragStartOrigin.x + deltaX, y: dragStartOrigin.y + deltaY))
    }

    override func mouseUp(with event: NSEvent) {
        if didDrag {
            NSCursor.pop()
            didDrag = false
            let current = NSEvent.mouseLocation
            let deltaX = current.x - dragStartMouse.x
            let deltaY = current.y - dragStartMouse.y
            onDragEnd?(current, NSPoint(x: dragStartOrigin.x + deltaX, y: dragStartOrigin.y + deltaY))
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

// MARK: - Formas côncavas para as 4 bordas da tela

private struct SideDockShape: Shape {
    var edge: SideDockEdge
    var flare: CGFloat
    var cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        switch edge {
        case .right:
            let f = min(flare, rect.height / 4)
            let r = min(cornerRadius, rect.width - f, (rect.height - 2 * f) / 2)
            path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addArc(center: CGPoint(x: rect.maxX - f, y: rect.minY),
                        radius: f, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
            path.addLine(to: CGPoint(x: rect.minX + r, y: rect.minY + f))
            path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.minY + f + r),
                              control: CGPoint(x: rect.minX, y: rect.minY + f))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - f - r))
            path.addQuadCurve(to: CGPoint(x: rect.minX + r, y: rect.maxY - f),
                              control: CGPoint(x: rect.minX, y: rect.maxY - f))
            path.addLine(to: CGPoint(x: rect.maxX - f, y: rect.maxY - f))
            path.addArc(center: CGPoint(x: rect.maxX - f, y: rect.maxY),
                        radius: f, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
            path.closeSubpath()

        case .left:
            let f = min(flare, rect.height / 4)
            let r = min(cornerRadius, rect.width - f, (rect.height - 2 * f) / 2)
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addArc(center: CGPoint(x: rect.minX + f, y: rect.minY),
                        radius: f, startAngle: .degrees(180), endAngle: .degrees(90), clockwise: true)
            path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY + f))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + f + r),
                              control: CGPoint(x: rect.maxX, y: rect.minY + f))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - f - r))
            path.addQuadCurve(to: CGPoint(x: rect.maxX - r, y: rect.maxY - f),
                              control: CGPoint(x: rect.maxX, y: rect.maxY - f))
            path.addLine(to: CGPoint(x: rect.minX + f, y: rect.maxY - f))
            path.addArc(center: CGPoint(x: rect.minX + f, y: rect.maxY),
                        radius: f, startAngle: .degrees(270), endAngle: .degrees(180), clockwise: true)
            path.closeSubpath()

        case .top:
            let f = min(flare, rect.width / 4)
            let r = min(cornerRadius, rect.height - f, (rect.width - 2 * f) / 2)
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addArc(center: CGPoint(x: rect.minX, y: rect.minY + f),
                        radius: f, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
            path.addLine(to: CGPoint(x: rect.minX + f, y: rect.maxY - r))
            path.addQuadCurve(to: CGPoint(x: rect.minX + f + r, y: rect.maxY),
                              control: CGPoint(x: rect.minX + f, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.maxX - f - r, y: rect.maxY))
            path.addQuadCurve(to: CGPoint(x: rect.maxX - f, y: rect.maxY - r),
                              control: CGPoint(x: rect.maxX - f, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.maxX - f, y: rect.minY + f))
            path.addArc(center: CGPoint(x: rect.maxX, y: rect.minY + f),
                        radius: f, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
            path.closeSubpath()

        case .bottom:
            let f = min(flare, rect.width / 4)
            let r = min(cornerRadius, rect.height - f, (rect.width - 2 * f) / 2)
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addArc(center: CGPoint(x: rect.minX, y: rect.maxY - f),
                        radius: f, startAngle: .degrees(90), endAngle: .degrees(0), clockwise: true)
            path.addLine(to: CGPoint(x: rect.minX + f, y: rect.minY + r))
            path.addQuadCurve(to: CGPoint(x: rect.minX + f + r, y: rect.minY),
                              control: CGPoint(x: rect.minX + f, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX - f - r, y: rect.minY))
            path.addQuadCurve(to: CGPoint(x: rect.maxX - f, y: rect.minY + r),
                              control: CGPoint(x: rect.maxX - f, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX - f, y: rect.maxY - f))
            path.addArc(center: CGPoint(x: rect.maxX, y: rect.maxY - f),
                        radius: f, startAngle: .degrees(180), endAngle: .degrees(90), clockwise: true)
            path.closeSubpath()
        }
        return path
    }
}

/// Arco concêntrico à curva côncava da alça do rail, sempre paralelo a ela.
private struct ConcentricHandleArc: Shape {
    var edge: SideDockEdge
    var flare: CGFloat
    var inset: CGFloat = 6.5

    func path(in rect: CGRect) -> Path {
        let radius = max(4, flare - inset)
        let center: CGPoint
        let start: Angle
        let end: Angle
        switch edge {
        case .right:
            center = CGPoint(x: rect.maxX - flare, y: rect.maxY)
            start = .degrees(-82)
            end = .degrees(-8)
        case .left:
            center = CGPoint(x: rect.minX + flare, y: rect.maxY)
            start = .degrees(188)
            end = .degrees(262)
        case .top:
            center = CGPoint(x: rect.maxX, y: rect.minY + flare)
            start = .degrees(188)
            end = .degrees(262)
        case .bottom:
            center = CGPoint(x: rect.maxX, y: rect.maxY - flare)
            start = .degrees(98)
            end = .degrees(172)
        }
        var path = Path()
        path.addArc(center: center, radius: radius, startAngle: start, endAngle: end, clockwise: false)
        return path
    }
}

private struct CalloutPointerTriangle: Shape {
    var edge: SideDockEdge

    func path(in rect: CGRect) -> Path {
        var path = Path()
        switch edge {
        case .right:
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        case .left:
            path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        case .top:
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        case .bottom:
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        }
        path.closeSubpath()
        return path
    }
}

// MARK: - View fixa do Rail (nunca redimensiona no hover)

private struct SideDockRailView: View {
    @ObservedObject var store: UsageStore
    @ObservedObject var memory: MemoryMonitor
    @ObservedObject var state: SideDockState

    var body: some View {
        if state.edge.isHorizontal {
            horizontalBody
        } else {
            verticalBody
        }
    }

    private var verticalBody: some View {
        let gearX = state.edge == .right
            ? SideDockOverlay.railWidth - SideDockOverlay.flare - 1
            : SideDockOverlay.flare + 1
        return ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                ForEach(state.items) { item in
                    verticalSlot(for: item)
                        .frame(width: SideDockOverlay.railWidth, height: SideDockOverlay.itemHeight)
                }
            }
            .padding(.vertical, SideDockOverlay.flare + SideDockOverlay.railVerticalPadding)
            .frame(width: SideDockOverlay.railWidth, height: state.railLength)
            .background(
                SideDockShape(edge: state.edge,
                              flare: SideDockOverlay.flare,
                              cornerRadius: SideDockOverlay.cornerRadius)
                    .fill(Color.black)
            )
            .overlay(concentricIdleArc(flare: SideDockOverlay.flare, inset: 6.5))

            gearCircle
                .position(x: gearX, y: state.railLength + 1)
        }
        .frame(width: SideDockOverlay.railWidth,
               height: state.railLength + SideDockOverlay.gearAreaHeight,
               alignment: .top)
    }

    private var horizontalBody: some View {
        let gearY = state.edge == .top
            ? SideDockOverlay.horizontalFlare - 1
            : SideDockOverlay.horizontalRailThickness - SideDockOverlay.horizontalFlare + 1
        return ZStack(alignment: .topLeading) {
            HStack(spacing: 0) {
                ForEach(state.items) { item in
                    horizontalSlot(for: item)
                        .frame(width: SideDockOverlay.horizontalItemWidth,
                               height: SideDockOverlay.horizontalRailThickness)
                }
            }
            .padding(.horizontal, SideDockOverlay.horizontalFlare + SideDockOverlay.horizontalPadding)
            .frame(width: state.railLength, height: SideDockOverlay.horizontalRailThickness)
            .background(
                SideDockShape(edge: state.edge,
                              flare: SideDockOverlay.horizontalFlare,
                              cornerRadius: SideDockOverlay.horizontalCornerRadius)
                    .fill(Color.black)
            )
            .overlay(concentricIdleArc(flare: SideDockOverlay.horizontalFlare, inset: 5.5))

            gearCircle
                .position(x: state.railLength + 2, y: gearY)
        }
        .frame(width: state.railLength + SideDockOverlay.gearAreaWidth,
               height: SideDockOverlay.horizontalRailThickness,
               alignment: .leading)
    }

    @ViewBuilder
    private func verticalSlot(for item: SideDockItem) -> some View {
        let isActive = state.calloutVisible && state.activeItem == item
        VStack(spacing: 4) {
            itemRing(for: item, size: 36, lineWidth: 3, iconScale: 1.0)
            Text(itemPercentText(for: item))
                .font(.system(size: 10.5, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundColor(.white.opacity(0.9))
        }
        .scaleEffect(isActive ? 1.07 : 1.0)
        .animation(Preferences.reduceMotion ? nil : .easeOut(duration: 0.16), value: isActive)
    }

    @ViewBuilder
    private func horizontalSlot(for item: SideDockItem) -> some View {
        let isActive = state.calloutVisible && state.activeItem == item
        HStack(spacing: 6) {
            itemRing(for: item, size: 26, lineWidth: 2.6, iconScale: 0.78)
            Text(itemPercentText(for: item))
                .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundColor(.white.opacity(0.92))
        }
        .scaleEffect(isActive ? 1.06 : 1.0)
        .animation(Preferences.reduceMotion ? nil : .easeOut(duration: 0.16), value: isActive)
    }

    @ViewBuilder
    private func itemRing(for item: SideDockItem, size: CGFloat, lineWidth: CGFloat, iconScale: CGFloat) -> some View {
        let iconsAnimated = state.dockHovered || state.calloutVisible
        switch item {
        case .claude:
            let fraction = store.usage?.session?.fraction ?? 0
            let color: Color = store.usageError != nil ? .gray : .claudeOrange
            CircularRingGauge(fraction: fraction, color: color, size: size, lineWidth: lineWidth) {
                ClaudeMascot(color: .white, pixel: 0.95 * iconScale, animated: iconsAnimated)
            }

        case .antigravity:
            let window = store.antigravity?.primarySession
            let color: Color = store.antigravityError != nil ? .gray : .antigravityMint
            CircularRingGauge(fraction: window?.fraction ?? 0, color: color, size: size, lineWidth: lineWidth) {
                AntigravityIcon(color: .white, size: 14 * iconScale, animated: iconsAnimated)
            }

        case .cpu:
            let fraction = memory.cpu?.totalFraction ?? 0
            CircularRingGauge(fraction: fraction, color: .cpuSky, size: size, lineWidth: lineWidth) {
                Image(systemName: "cpu")
                    .font(.system(size: 13 * iconScale, weight: .medium))
                    .foregroundColor(.white)
            }

        case .memory:
            let snapshot = memory.snapshot
            CircularRingGauge(fraction: snapshot?.fraction ?? 0, color: .memoryAmber, size: size, lineWidth: lineWidth) {
                Image(systemName: "memorychip")
                    .font(.system(size: 13 * iconScale, weight: .medium))
                    .foregroundColor(.white)
            }
        }
    }

    private func itemPercentText(for item: SideDockItem) -> String {
        switch item {
        case .claude:
            return percentText(store.usage?.session)
        case .antigravity:
            return percentText(store.antigravity?.primarySession)
        case .cpu:
            return memory.cpu.map { "\($0.percent)%" } ?? "–"
        case .memory:
            return memory.snapshot.map { "\($0.percent)%" } ?? "–"
        }
    }

    /// Linha curva perfeitamente concêntrica à curva côncava da alça do rail (visível em repouso).
    private func concentricIdleArc(flare: CGFloat, inset: CGFloat) -> some View {
        let showCircle = state.dockHovered || state.isDragging
        return ZStack {
            ConcentricHandleArc(edge: state.edge, flare: flare, inset: inset)
                .stroke(Color.black.opacity(0.9), style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
            ConcentricHandleArc(edge: state.edge, flare: flare, inset: inset)
                .stroke(Color.white.opacity(0.32), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
        }
        .opacity(showCircle ? 0 : 1)
    }

    /// Botão circular encaixado na curva da alça ao passar o mouse ou arrastar.
    private var gearCircle: some View {
        let showCircle = state.dockHovered || state.isDragging
        return Circle()
            .fill(Color.black)
            .frame(width: 26, height: 26)
            .overlay(Circle().stroke(Color.white.opacity(state.isDragging ? 0.35 : 0.14), lineWidth: 0.75))
            .overlay(
                Image(systemName: state.isDragging
                      ? "arrow.up.and.down.and.arrow.left.and.right"
                      : "gearshape")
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

    private var activeIndex: Int {
        state.items.firstIndex(of: state.activeItem) ?? 0
    }

    private var activeCenterY: CGFloat {
        state.railTopInCallout
            + SideDockOverlay.flare
            + SideDockOverlay.railVerticalPadding
            + CGFloat(activeIndex) * SideDockOverlay.itemHeight
            + SideDockOverlay.itemHeight / 2
    }

    private var cardTopY: CGFloat {
        max(10, min(activeCenterY - 56, state.calloutWindowHeight - 175))
    }

    private var pointerYInCard: CGFloat {
        max(22, activeCenterY - cardTopY)
    }

    private var activeCenterX: CGFloat {
        state.railLeadingInCallout
            + SideDockOverlay.horizontalFlare
            + SideDockOverlay.horizontalPadding
            + (CGFloat(activeIndex) + 0.5) * SideDockOverlay.horizontalItemWidth
    }

    private var cardLeadingX: CGFloat {
        let minX = SideDockOverlay.calloutShadowPad
        let maxX = max(minX, state.calloutWindowWidth - SideDockOverlay.calloutWidth - SideDockOverlay.calloutShadowPad)
        return max(minX, min(activeCenterX - SideDockOverlay.calloutWidth / 2, maxX))
    }

    private var pointerXInCard: CGFloat {
        max(22, min(activeCenterX - cardLeadingX, SideDockOverlay.calloutWidth - 22))
    }

    var body: some View {
        if let label = state.dragTargetLabel {
            dragBadge(label: label)
        } else if state.calloutMounted {
            calloutBody
        } else {
            Color.clear
        }
    }

    @ViewBuilder
    private func dragBadge(label: String) -> some View {
        let pill = HStack(spacing: 6) {
            Image(systemName: "display")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.claudeOrange)
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.white.opacity(0.95))
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(Capsule().fill(Color.obsidianSurface))
        .overlay(Capsule().stroke(Color.claudeOrange.opacity(0.45), lineWidth: 1))
        .shadow(color: .black.opacity(0.45), radius: 10, x: 0, y: 4)

        switch state.edge {
        case .right:
            let pillTopY = max(12, min(state.railTopInCallout + state.railLength / 2 - 16,
                                       state.calloutWindowHeight - 44))
            pill
                .padding(.trailing, SideDockOverlay.calloutGap + 4)
                .padding(.top, pillTopY)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        case .left:
            let pillTopY = max(12, min(state.railTopInCallout + state.railLength / 2 - 16,
                                       state.calloutWindowHeight - 44))
            pill
                .padding(.leading, SideDockOverlay.calloutGap + 4)
                .padding(.top, pillTopY)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        case .top:
            pill
                .padding(.top, SideDockOverlay.calloutGap + 4)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        case .bottom:
            pill
                .padding(.bottom, SideDockOverlay.calloutGap + 4)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
    }

    private var cardSurface: some View {
        VStack(alignment: .leading, spacing: 9) {
            switch state.activeItem {
            case .claude:
                claudeCallout
            case .antigravity:
                antigravityCallout
            case .cpu:
                cpuCallout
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
        .shadow(color: .black.opacity(0.45), radius: 12, x: 0, y: 5)
    }

    @ViewBuilder
    private var calloutBody: some View {
        switch state.edge {
        case .right:
            HStack(alignment: .top, spacing: 0) {
                cardSurface
                CalloutPointerTriangle(edge: .right)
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

        case .left:
            HStack(alignment: .top, spacing: 0) {
                CalloutPointerTriangle(edge: .left)
                    .fill(Color.obsidianSurface)
                    .frame(width: SideDockOverlay.pointerWidth, height: 12)
                    .offset(x: 1, y: pointerYInCard - 6)
                cardSurface
            }
            .padding(.leading, SideDockOverlay.calloutGap)
            .padding(.top, cardTopY)
            .scaleEffect(state.calloutVisible ? 1.0 : 0.94, anchor: .leading)
            .offset(x: state.calloutVisible ? 0 : -8)
            .opacity(state.calloutVisible ? 1 : 0)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

        case .top:
            VStack(alignment: .leading, spacing: 0) {
                CalloutPointerTriangle(edge: .top)
                    .fill(Color.obsidianSurface)
                    .frame(width: 12, height: SideDockOverlay.pointerWidth)
                    .offset(x: pointerXInCard - 6, y: 1)
                cardSurface
            }
            .padding(.leading, cardLeadingX)
            .padding(.top, SideDockOverlay.calloutGap)
            .scaleEffect(state.calloutVisible ? 1.0 : 0.94, anchor: .top)
            .offset(y: state.calloutVisible ? 0 : -8)
            .opacity(state.calloutVisible ? 1 : 0)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

        case .bottom:
            VStack(alignment: .leading, spacing: 0) {
                cardSurface
                CalloutPointerTriangle(edge: .bottom)
                    .fill(Color.obsidianSurface)
                    .frame(width: 12, height: SideDockOverlay.pointerWidth)
                    .offset(x: pointerXInCard - 6, y: -1)
            }
            .padding(.leading, cardLeadingX)
            .padding(.bottom, SideDockOverlay.calloutGap)
            .scaleEffect(state.calloutVisible ? 1.0 : 0.94, anchor: .bottom)
            .offset(y: state.calloutVisible ? 0 : 8)
            .opacity(state.calloutVisible ? 1 : 0)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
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
    private var cpuCallout: some View {
        HStack(spacing: 7) {
            Image(systemName: "cpu")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.cpuSky)
            Text(L("CPU"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.white)
            if let cpu = memory.cpu {
                Text(L("%d cores", cpu.coreCount))
                    .font(.system(size: 10))
                    .foregroundColor(.white.opacity(0.45))
            }
            Spacer()
            if let cpu = memory.cpu {
                Text("\(cpu.percent)%")
                    .font(.system(size: 11.5, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundColor(.cpuSky)
            }
        }

        if let cpu = memory.cpu {
            if memory.cpuHistory.count >= 2 {
                MiniSparkline(values: memory.cpuHistory, color: .cpuSky, height: 26)
            }

            TactileProgressBar(fraction: cpu.totalFraction, color: .cpuSky, height: 6)

            HStack(spacing: 12) {
                textStat(L("User"), value: "\(cpu.userPercent)%")
                textStat(L("System"), value: "\(cpu.systemPercent)%")
                textStat(L("Load"), value: String(format: "%.2f", cpu.load1))
            }

            Divider().background(Color.obsidianBorder)

            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    Circle()
                        .fill(thermalColor(memory.thermal))
                        .frame(width: 6, height: 6)
                    Text(memory.thermal.title)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.white.opacity(0.75))
                }
                if let battery = memory.battery {
                    Spacer(minLength: 4)
                    HStack(spacing: 3) {
                        Image(systemName: battery.symbolName)
                            .font(.system(size: 10))
                            .foregroundColor(battery.isCharging ? .antigravityMint : .white.opacity(0.75))
                        Text(battery.shortStatus)
                            .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                            .foregroundColor(.white.opacity(0.75))
                    }
                }
                Spacer(minLength: 4)
                Text("\(L("Uptime")) \(memory.uptimeText)")
                    .font(.system(size: 9.5).monospacedDigit())
                    .foregroundColor(.white.opacity(0.5))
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
                }
            }

            if !memory.topProcesses.isEmpty {
                Divider().background(Color.obsidianBorder)
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("Top processes"))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.55))
                    ForEach(memory.topProcesses) { proc in
                        HStack(spacing: 6) {
                            Text(proc.name)
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundColor(.white.opacity(0.85))
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Spacer()
                            Text(String(format: "%.1f%%", proc.cpuPercent))
                                .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                                .foregroundColor(.cpuSky)
                        }
                    }
                }
            }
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
            if let snapshot = memory.snapshot, snapshot.pressure != .normal {
                Text(snapshot.pressure.title)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundColor(.black)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(snapshot.pressure == .critical ? Color.red : Color.memoryAmber, in: Capsule())
            }
            Spacer()
            if let snapshot = memory.snapshot {
                Text(snapshot.summary)
                    .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                    .foregroundColor(.white.opacity(0.75))
            }
        }

        if let snapshot = memory.snapshot {
            TactileProgressBar(fraction: snapshot.fraction, color: .memoryAmber, height: 6)

            HStack(spacing: 10) {
                memoryStat(L("App"), gb: Double(snapshot.appBytes) / 1_073_741_824)
                memoryStat(L("Wired"), gb: Double(snapshot.wiredBytes) / 1_073_741_824)
                memoryStat(L("Compressed"), gb: Double(snapshot.compressedBytes) / 1_073_741_824)
                memoryStat(L("Swap"), gb: snapshot.swapUsedGB)
            }
        }

        if let disk = memory.disk {
            Divider().background(Color.obsidianBorder)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: "internaldrive")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.65))
                    Text(L("Disk"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.88))
                    Spacer()
                    Text(L("%@ free", String(format: "%.0f GB", disk.freeGB)))
                        .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                        .foregroundColor(.antigravityMint)
                }
                TactileProgressBar(fraction: disk.fraction, color: .white.opacity(0.75), height: 4.5)
                Text(disk.summary)
                    .font(.system(size: 9.5).monospacedDigit())
                    .foregroundColor(.white.opacity(0.5))
            }
        }
    }

    private func textStat(_ label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 9.5))
                .foregroundColor(.white.opacity(0.45))
            Text(value)
                .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                .foregroundColor(.white.opacity(0.88))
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
