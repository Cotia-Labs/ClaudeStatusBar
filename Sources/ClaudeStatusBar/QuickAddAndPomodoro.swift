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

                Text("⌥⌘R")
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

// MARK: - Atalho Global (⌥⌘R via Carbon HIToolbox)

final class GlobalHotKeyManager {
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandler: EventHandlerRef?
    fileprivate let onTrigger: @MainActor () -> Void

    init(onTrigger: @escaping @MainActor () -> Void) {
        self.onTrigger = onTrigger
        register()
    }

    deinit {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        if let eventHandler { RemoveEventHandler(eventHandler) }
    }

    private func register() {
        var spec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let refCon = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, userData -> OSStatus in
                guard let userData else { return noErr }
                let manager = Unmanaged<GlobalHotKeyManager>.fromOpaque(userData).takeUnretainedValue()
                DispatchQueue.main.async {
                    manager.onTrigger()
                }
                return noErr
            },
            1,
            &spec,
            refCon,
            &eventHandler
        )

        let hotKeyID = EventHotKeyID(signature: 0x43534252, id: 1) // "CSBR"
        let modifiers = UInt32(cmdKey | optionKey)
        RegisterEventHotKey(UInt32(kVK_ANSI_R), modifiers, hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
    }
}
