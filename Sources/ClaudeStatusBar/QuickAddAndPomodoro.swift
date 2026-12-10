import AppKit
import Carbon.HIToolbox
import SwiftUI

// MARK: - Modo Foco (Pomodoro)

/// Timer Pomodoro integrado ao mascote (25/5 por padrão, parametrizável).
@MainActor
final class PomodoroManager: ObservableObject {
    enum Phase: Equatable {
        case idle
        case focus
        case breakTime
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var remainingSeconds: Int = 0
    @Published private(set) var isPaused = false

    var onPhaseCompleted: ((Phase) -> Void)?
    var onNotify: ((String, String) -> Void)?

    private var timer: Timer?

    var isActive: Bool { phase != .idle }

    var formattedRemaining: String {
        let m = max(0, remainingSeconds) / 60
        let s = max(0, remainingSeconds) % 60
        return String(format: "%02d:%02d", m, s)
    }

    func startFocus(minutes: Int = Preferences.pomodoroFocusMinutes) {
        phase = .focus
        remainingSeconds = max(1, minutes) * 60
        isPaused = false
        startTimer()
    }

    func startBreak(minutes: Int = Preferences.pomodoroBreakMinutes) {
        phase = .breakTime
        remainingSeconds = max(1, minutes) * 60
        isPaused = false
        startTimer()
    }

    func togglePause() {
        guard isActive else { return }
        isPaused.toggle()
    }

    func stop() {
        phase = .idle
        remainingSeconds = 0
        isPaused = false
        timer?.invalidate()
        timer = nil
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer?.tolerance = 0.2
    }

    private func tick() {
        guard isActive, !isPaused else { return }
        if remainingSeconds > 1 {
            remainingSeconds -= 1
            return
        }

        let finished = phase
        switch finished {
        case .focus:
            MascotSoundEffect.play(.pomodoroEnd)
            onNotify?(
                L("Focus session complete!"),
                L("Time for a %d min break.", Preferences.pomodoroBreakMinutes)
            )
            onPhaseCompleted?(.focus)
            startBreak(minutes: Preferences.pomodoroBreakMinutes)

        case .breakTime:
            MascotSoundEffect.play(.complete)
            onNotify?(
                L("Break finished"),
                L("Ready for the next focus block.")
            )
            onPhaseCompleted?(.breakTime)
            stop()

        case .idle:
            stop()
        }
    }
}

// MARK: - Barra Rápida Flutuante (estilo Spotlight, ⌥⌘R)

private final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

@MainActor
final class QuickReminderBarController: NSObject, NSWindowDelegate {
    private let store: MascotReminderStore
    private var panel: KeyablePanel?
    private var localKeyMonitor: Any?

    init(store: MascotReminderStore) {
        self.store = store
    }

    func toggle() {
        if let panel, panel.isVisible {
            close()
        } else {
            show()
        }
    }

    func show() {
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) }
            ?? NSScreen.main
            ?? NSScreen.screens.first
        guard let screen else { return }

        if let existing = panel {
            position(existing, on: screen)
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let view = QuickReminderBarView(
            store: store,
            onClose: { [weak self] in self?.close() }
        )
        let host = NSHostingController(rootView: view)
        let size = NSSize(width: 420, height: 100)
        let win = KeyablePanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        win.level = .floating
        win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        win.backgroundColor = .clear
        win.isOpaque = false
        win.hasShadow = false
        win.isMovableByWindowBackground = true
        win.hidesOnDeactivate = true
        win.delegate = self
        win.contentViewController = host
        position(win, on: screen)
        panel = win

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53, self?.panel?.isVisible == true {
                self?.close()
                return nil
            }
            return event
        }

        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func close() {
        panel?.orderOut(nil)
    }

    func windowDidResignKey(_ notification: Notification) {
        close()
    }

    private func position(_ window: NSWindow, on screen: NSScreen) {
        let visible = screen.visibleFrame
        let x = round(visible.midX - window.frame.width / 2)
        let y = round(visible.maxY - visible.height * 0.28 - window.frame.height / 2)
        window.setFrameOrigin(NSPoint(x: x, y: max(visible.minY + 40, y)))
    }
}

private struct QuickReminderBarView: View {
    @ObservedObject var store: MascotReminderStore
    var onClose: () -> Void

    @State private var text = ""
    @State private var selectedMinutes = Preferences.reminderDefaultMinutes
    @State private var isRecurring = false
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 9) {
                Image(systemName: "bell.badge.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.memoryAmber)

                TextField(L("Quick reminder (e.g. Review PR 30m)…"), text: $text)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundColor(.white)
                    .focused($isFocused)
                    .onSubmit(submit)

                let shortcutText = Preferences.hotKeyBinding(for: .quickReminder).displayString
                Text(shortcutText)
                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                    .foregroundColor(.white.opacity(0.45))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Color.white.opacity(0.08), in: Capsule())
            }

            HStack(spacing: 6) {
                ForEach([15, 30, 45, 60], id: \.self) { mins in
                    let selected = selectedMinutes == mins
                    Button {
                        selectedMinutes = mins
                    } label: {
                        Text(mins == 60 ? "1h" : "\(mins)m")
                            .font(.system(size: 10, weight: selected ? .semibold : .medium, design: .rounded))
                            .foregroundColor(selected ? .black : .white.opacity(0.76))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(selected ? Color.memoryAmber : Color.white.opacity(0.08), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    isRecurring.toggle()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "repeat")
                            .font(.system(size: 9.5, weight: .bold))
                        Text(L("Repeat"))
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundColor(isRecurring ? .black : .white.opacity(0.78))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(isRecurring ? Color.antigravityMint : Color.white.opacity(0.08), in: Capsule())
                }
                .buttonStyle(.plain)

                Spacer()

                Button(action: submit) {
                    Text(L("Add"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(.black)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 4)
                        .background(
                            text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                ? Color.claudeOrange.opacity(0.45)
                                : Color.claudeOrange,
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(width: 420)
        .background(
            ZStack {
                Color.obsidianSurface
                DotMatrixBackground(opacity: 0.08)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .stroke(Color.obsidianBorder, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.55), radius: 18, x: 0, y: 8)
        .preferredColorScheme(.dark)
        .onAppear {
            DispatchQueue.main.async { isFocused = true }
        }
    }

    private func submit() {
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return }

        let parsed = Self.parseInput(raw, fallbackMinutes: selectedMinutes, fallbackRecurring: isRecurring)
        store.add(title: parsed.title, intervalMinutes: parsed.minutes, isRecurring: parsed.recurring)
        MascotSoundEffect.play(.reminder)
        text = ""
        onClose()
    }

    private static func parseInput(
        _ input: String,
        fallbackMinutes: Int,
        fallbackRecurring: Bool
    ) -> (title: String, minutes: Int, recurring: Bool) {
        var working = input
        var recurring = fallbackRecurring
        if working.hasSuffix("*") {
            recurring = true
            working = String(working.dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let parts = working.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        if parts.count >= 2, let last = parts.last {
            let lower = last.lowercased()
            if lower.hasSuffix("m"), let val = Int(lower.dropLast()), val > 0 {
                let title = parts.dropLast().joined(separator: " ")
                return (title, min(480, val), recurring)
            }
            if lower.hasSuffix("h"), let val = Int(lower.dropLast()), val > 0 {
                let title = parts.dropLast().joined(separator: " ")
                return (title, min(480, val * 60), recurring)
            }
        }
        return (working, fallbackMinutes, recurring)
    }
}

// MARK: - Atalhos Globais (Carbon HIToolbox)

enum HotKeyAction: String, CaseIterable, Identifiable, Codable {
    case quickReminder
    case pomodoroToggle
    case toggleMascot
    case openStudio

    var id: String { rawValue }

    var hotKeyID: UInt32 {
        switch self {
        case .quickReminder: return 1
        case .pomodoroToggle: return 2
        case .toggleMascot: return 3
        case .openStudio: return 4
        }
    }

    init?(hotKeyID: UInt32) {
        switch hotKeyID {
        case 1: self = .quickReminder
        case 2: self = .pomodoroToggle
        case 3: self = .toggleMascot
        case 4: self = .openStudio
        default: return nil
        }
    }

    var defaultBinding: HotKeyBinding {
        let defaultModifiers = UInt32(cmdKey | optionKey)
        switch self {
        case .quickReminder:
            return HotKeyBinding(keyCode: UInt32(kVK_ANSI_R), carbonModifiers: defaultModifiers, isEnabled: true)
        case .pomodoroToggle:
            return HotKeyBinding(keyCode: UInt32(kVK_ANSI_P), carbonModifiers: defaultModifiers, isEnabled: true)
        case .toggleMascot:
            return HotKeyBinding(keyCode: UInt32(kVK_ANSI_M), carbonModifiers: defaultModifiers, isEnabled: true)
        case .openStudio:
            return HotKeyBinding(keyCode: UInt32(kVK_ANSI_S), carbonModifiers: defaultModifiers, isEnabled: true)
        }
    }

    var title: String {
        switch self {
        case .quickReminder: return L("Quick reminder")
        case .pomodoroToggle: return L("Toggle Pomodoro")
        case .toggleMascot: return L("Show/hide mascot")
        case .openStudio: return L("Open Mascot Studio")
        }
    }

    var subtitle: String {
        switch self {
        case .quickReminder: return L("Create or edit a timed task")
        case .pomodoroToggle: return L("Start, pause or resume focus")
        case .toggleMascot: return L("Show or hide the desktop mascot")
        case .openStudio: return L("Open appearance, behavior & shortcuts")
        }
    }
}

struct HotKeyBinding: Codable, Equatable {
    var keyCode: UInt32
    var carbonModifiers: UInt32
    var isEnabled: Bool

    var displayString: String {
        var parts = ""
        if (carbonModifiers & UInt32(controlKey)) != 0 { parts += "⌃" }
        if (carbonModifiers & UInt32(optionKey)) != 0 { parts += "⌥" }
        if (carbonModifiers & UInt32(shiftKey)) != 0 { parts += "⇧" }
        if (carbonModifiers & UInt32(cmdKey)) != 0 { parts += "⌘" }
        return parts + Self.keyLabel(for: keyCode)
    }

    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var result: UInt32 = 0
        if flags.contains(.control) { result |= UInt32(controlKey) }
        if flags.contains(.option) { result |= UInt32(optionKey) }
        if flags.contains(.shift) { result |= UInt32(shiftKey) }
        if flags.contains(.command) { result |= UInt32(cmdKey) }
        return result
    }

    private static func keyLabel(for keyCode: UInt32) -> String {
        keyNames[keyCode] ?? "#\(keyCode)"
    }

    private static let keyNames: [UInt32: String] = [
        UInt32(kVK_ANSI_A): "A", UInt32(kVK_ANSI_B): "B", UInt32(kVK_ANSI_C): "C",
        UInt32(kVK_ANSI_D): "D", UInt32(kVK_ANSI_E): "E", UInt32(kVK_ANSI_F): "F",
        UInt32(kVK_ANSI_G): "G", UInt32(kVK_ANSI_H): "H", UInt32(kVK_ANSI_I): "I",
        UInt32(kVK_ANSI_J): "J", UInt32(kVK_ANSI_K): "K", UInt32(kVK_ANSI_L): "L",
        UInt32(kVK_ANSI_M): "M", UInt32(kVK_ANSI_N): "N", UInt32(kVK_ANSI_O): "O",
        UInt32(kVK_ANSI_P): "P", UInt32(kVK_ANSI_Q): "Q", UInt32(kVK_ANSI_R): "R",
        UInt32(kVK_ANSI_S): "S", UInt32(kVK_ANSI_T): "T", UInt32(kVK_ANSI_U): "U",
        UInt32(kVK_ANSI_V): "V", UInt32(kVK_ANSI_W): "W", UInt32(kVK_ANSI_X): "X",
        UInt32(kVK_ANSI_Y): "Y", UInt32(kVK_ANSI_Z): "Z",
        UInt32(kVK_ANSI_0): "0", UInt32(kVK_ANSI_1): "1", UInt32(kVK_ANSI_2): "2",
        UInt32(kVK_ANSI_3): "3", UInt32(kVK_ANSI_4): "4", UInt32(kVK_ANSI_5): "5",
        UInt32(kVK_ANSI_6): "6", UInt32(kVK_ANSI_7): "7", UInt32(kVK_ANSI_8): "8",
        UInt32(kVK_ANSI_9): "9",
        UInt32(kVK_ANSI_Minus): "-", UInt32(kVK_ANSI_Equal): "=",
        UInt32(kVK_ANSI_LeftBracket): "[", UInt32(kVK_ANSI_RightBracket): "]",
        UInt32(kVK_ANSI_Semicolon): ";", UInt32(kVK_ANSI_Quote): "'",
        UInt32(kVK_ANSI_Comma): ",", UInt32(kVK_ANSI_Period): ".",
        UInt32(kVK_ANSI_Slash): "/", UInt32(kVK_ANSI_Backslash): "\\",
        UInt32(kVK_ANSI_Grave): "`",
        UInt32(kVK_Space): "Space", UInt32(kVK_Return): "↩", UInt32(kVK_Tab): "⇥",
        UInt32(kVK_Delete): "⌫", UInt32(kVK_ForwardDelete): "⌦",
        UInt32(kVK_UpArrow): "↑", UInt32(kVK_DownArrow): "↓",
        UInt32(kVK_LeftArrow): "←", UInt32(kVK_RightArrow): "→",
        UInt32(kVK_F1): "F1", UInt32(kVK_F2): "F2", UInt32(kVK_F3): "F3",
        UInt32(kVK_F4): "F4", UInt32(kVK_F5): "F5", UInt32(kVK_F6): "F6",
        UInt32(kVK_F7): "F7", UInt32(kVK_F8): "F8", UInt32(kVK_F9): "F9",
        UInt32(kVK_F10): "F10", UInt32(kVK_F11): "F11", UInt32(kVK_F12): "F12"
    ]
}

final class GlobalHotKeyManager {
    private static let signature: OSType = 0x43534252 // "CSBR"

    private var hotKeyRefs: [UInt32: EventHotKeyRef] = [:]
    private var eventHandler: EventHandlerRef?
    private var isSuspended = false
    fileprivate let onAction: @MainActor (HotKeyAction) -> Void

    init(onAction: @escaping @MainActor (HotKeyAction) -> Void) {
        self.onAction = onAction
        installHandler()
        reload()
    }

    deinit {
        unregisterAll()
        if let eventHandler { RemoveEventHandler(eventHandler) }
    }

    func reload() {
        unregisterAll()
        guard !isSuspended else { return }

        for action in HotKeyAction.allCases {
            let binding = Preferences.hotKeyBinding(for: action)
            guard binding.isEnabled else { continue }

            var ref: EventHotKeyRef?
            let hotKeyID = EventHotKeyID(signature: Self.signature, id: action.hotKeyID)
            let status = RegisterEventHotKey(
                binding.keyCode,
                binding.carbonModifiers,
                hotKeyID,
                GetApplicationEventTarget(),
                0,
                &ref
            )
            if status == noErr, let ref {
                hotKeyRefs[action.hotKeyID] = ref
            }
        }
    }

    func setSuspended(_ suspended: Bool) {
        guard isSuspended != suspended else { return }
        isSuspended = suspended
        if suspended {
            unregisterAll()
        } else {
            reload()
        }
    }

    private func unregisterAll() {
        for ref in hotKeyRefs.values {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
    }

    private func installHandler() {
        var spec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let refCon = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData -> OSStatus in
                guard let event, let userData else { return noErr }
                var pressedID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &pressedID
                )
                guard status == noErr,
                      let action = HotKeyAction(hotKeyID: pressedID.id) else {
                    return noErr
                }
                let manager = Unmanaged<GlobalHotKeyManager>.fromOpaque(userData).takeUnretainedValue()
                DispatchQueue.main.async {
                    manager.onAction(action)
                }
                return noErr
            },
            1,
            &spec,
            refCon,
            &eventHandler
        )
    }
}
