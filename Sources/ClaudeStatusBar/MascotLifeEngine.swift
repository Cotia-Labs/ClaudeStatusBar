import AppKit
import ApplicationServices
import Foundation
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Tamanho e Velocidade do Mascote

enum MascotScale: String, CaseIterable, Identifiable, Sendable {
    case small
    case normal
    case large

    var id: String { rawValue }

    var multiplier: CGFloat {
        switch self {
        case .small: return 0.78
        case .normal: return 1.0
        case .large: return 1.32
        }
    }

    var pixelSize: CGFloat {
        2.5 * multiplier
    }

    var frameHeight: CGFloat {
        round(66 * multiplier)
    }

    var title: String {
        switch self {
        case .small: return L("Small")
        case .normal: return L("Normal")
        case .large: return L("Large")
        }
    }
}

enum MascotWalkSpeed: String, CaseIterable, Identifiable, Sendable {
    case calm
    case normal
    case energetic

    var id: String { rawValue }

    var pointsPerSecond: CGFloat {
        switch self {
        case .calm: return 24
        case .normal: return 42
        case .energetic: return 68
        }
    }

    var title: String {
        switch self {
        case .calm: return L("Calm")
        case .normal: return L("Normal")
        case .energetic: return L("Energetic")
        }
    }
}

// MARK: - Monitor de Música (Spotify & Apple Music)

/// Observa notificações distribuídas do Spotify e do Apple Music sem precisar de AppleScript.
@MainActor
final class MusicPlaybackMonitor: ObservableObject {
    @Published private(set) var isPlaying = false
    @Published private(set) var currentTrack: String?

    private nonisolated(unsafe) var observers: [NSObjectProtocol] = []

    init() {
        let center = DistributedNotificationCenter.default()
        let names = [
            NSNotification.Name("com.spotify.client.PlaybackStateChanged"),
            NSNotification.Name("com.apple.Music.playerInfo")
        ]
        for name in names {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] notification in
                let info = notification.userInfo
                let playerState = info?["Player State"] as? String
                let trackName = info?["Name"] as? String
                let artist = info?["Artist"] as? String
                MainActor.assumeIsolated {
                    self?.handlePlaybackEvent(playerState: playerState, name: trackName, artist: artist)
                }
            }
            observers.append(token)
        }
    }

    deinit {
        let center = DistributedNotificationCenter.default()
        for token in observers {
            center.removeObserver(token)
        }
    }

    private func handlePlaybackEvent(playerState: String?, name: String?, artist: String?) {
        guard let playerState else { return }
        let playing = (playerState == "Playing")
        isPlaying = playing
        if playing, let name, !name.isEmpty {
            if let artist, !artist.isEmpty {
                currentTrack = "\(name) — \(artist)"
            } else {
                currentTrack = name
            }
        } else if !playing {
            currentTrack = nil
        }
    }
}

// MARK: - Guardião de Foco do Pomodoro

/// Monitora trocas de aplicativo durante sessões de foco do Pomodoro e alerta ao abrir apps de distração.
@MainActor
final class PomodoroDistractionGuard {
    var isFocusActive: () -> Bool = { false }
    var onDistraction: ((String) -> Void)?

    private nonisolated(unsafe) var observer: NSObjectProtocol?
    private var lastAlertByApp: [String: Date] = [:]
    private let perAppCooldown: TimeInterval = 25

    init() {
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let pid = app?.processIdentifier ?? 0
            let name = app?.localizedName
            let bundle = app?.bundleIdentifier
            MainActor.assumeIsolated {
                self?.checkActivatedApp(pid: pid, localizedName: name, bundleIdentifier: bundle)
            }
        }
    }

    deinit {
        if let observer {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
    }

    private func checkActivatedApp(pid: pid_t, localizedName: String?, bundleIdentifier: String?) {
        guard Preferences.distractionGuardEnabled, isFocusActive() else { return }
        guard pid != ProcessInfo.processInfo.processIdentifier else { return }

        let watched = Preferences.distractionAppsList
        guard !watched.isEmpty else { return }

        let candidates = [localizedName, bundleIdentifier].compactMap { $0?.lowercased() }
        guard !candidates.isEmpty else { return }

        let matched = watched.contains { needle in
            let lower = needle.lowercased()
            return candidates.contains { $0.contains(lower) }
        }
        guard matched else { return }

        let displayName = localizedName ?? bundleIdentifier ?? "App"
        let key = displayName.lowercased()
        let now = Date()
        if let last = lastAlertByApp[key], now.timeIntervalSince(last) < perAppCooldown {
            return
        }
        lastAlertByApp[key] = now
        onDistraction?(displayName)
    }
}

// MARK: - Rastreamento da Janela Ativa (Accessibility opcional)

/// Lê a geometria da janela em foco via Accessibility API para permitir que o mascote sente no topo dela.
@MainActor
enum ActiveWindowTracker {
    struct WindowTarget: Equatable {
        let pid: pid_t
        let appName: String
        let frame: NSRect
        let screen: NSScreen
    }

    static var isTrusted: Bool {
        AXIsProcessTrusted()
    }

    static func requestPermission() {
        let options = ["AXTrustedCheckOptionPrompt" as CFString: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    static func frontmostWindow() -> WindowTarget? {
        guard isTrusted,
              let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              let primaryMaxY = NSScreen.screens.first?.frame.maxY else {
            return nil
        }

        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        var windowValue: CFTypeRef?
        let focusErr = AXUIElementCopyAttributeValue(appElement, "AXFocusedWindow" as CFString, &windowValue)
        guard focusErr == .success, let rawWindow = windowValue else {
            return nil
        }
        let windowElement = unsafeBitCast(rawWindow, to: AXUIElement.self)

        var posValue: CFTypeRef?
        var sizeValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(windowElement, "AXPosition" as CFString, &posValue) == .success,
              AXUIElementCopyAttributeValue(windowElement, "AXSize" as CFString, &sizeValue) == .success,
              let rawPos = posValue,
              let rawSize = sizeValue else {
            return nil
        }

        let axPos = unsafeBitCast(rawPos, to: AXValue.self)
        let axSize = unsafeBitCast(rawSize, to: AXValue.self)
        var cgPoint = CGPoint.zero
        var cgSize = CGSize.zero
        guard AXValueGetValue(axPos, .cgPoint, &cgPoint),
              AXValueGetValue(axSize, .cgSize, &cgSize) else {
            return nil
        }

        guard cgSize.width >= 280, cgSize.height >= 180 else {
            return nil
        }

        // Converte coordenadas AX (origem topo-esquerda da tela principal) para AppKit (origem base-esquerda).
        let bottomY = primaryMaxY - cgPoint.y - cgSize.height
        let rect = NSRect(x: cgPoint.x, y: bottomY, width: cgSize.width, height: cgSize.height)
        let center = NSPoint(x: rect.midX, y: rect.midY)
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(center) }) else {
            return nil
        }

        // Ignora janelas em tela cheia ou coladas no topo atrás da barra de menus.
        guard rect.maxY <= screen.visibleFrame.maxY - 24 else {
            return nil
        }

        return WindowTarget(
            pid: app.processIdentifier,
            appName: app.localizedName ?? "App",
            frame: rect,
            screen: screen
        )
    }
}

// MARK: - Gamificação Leve (XP, Nível & Streak Semanal)

@MainActor
final class MascotProgressStore: ObservableObject {
    struct Snapshot: Codable {
        var totalXP: Int = 0
        var pomodorosCompleted: Int = 0
        var remindersCompleted: Int = 0
        var codingSessions: Int = 0
        var currentStreakDays: Int = 0
        var lastActiveDay: String?
        var dailyFocusCounts: [String: Int] = [:]
    }

    struct DayStat: Identifiable {
        let id: String
        let label: String
        let count: Int
        let isToday: Bool
    }

    @Published private(set) var snapshot: Snapshot

    private var lastCodingRewardAt = Date.distantPast
    private static let dayFormatter: DateFormatter = {
        let df = DateFormatter()
        df.calendar = Calendar(identifier: .gregorian)
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy-MM-dd"
        return df
    }()

    private static let shortWeekdayFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale.current
        df.dateFormat = "EEEEE"
        return df
    }()

    init() {
        if let data = Preferences.mascotProgressData,
           let decoded = try? JSONDecoder().decode(Snapshot.self, from: data) {
            self.snapshot = decoded
        } else {
            self.snapshot = Snapshot()
        }
    }

    var level: Int {
        max(1, Int(floor(sqrt(Double(snapshot.totalXP) / 25.0))) + 1)
    }

    var levelFloorXP: Int {
        (level - 1) * (level - 1) * 25
    }

    var nextLevelXP: Int {
        level * level * 25
    }

    var levelProgress: Double {
        let span = max(1, nextLevelXP - levelFloorXP)
        let current = max(0, snapshot.totalXP - levelFloorXP)
        return min(1.0, Double(current) / Double(span))
    }

    var rankTitle: String {
        switch level {
        case 1...2: return L("Apprentice")
        case 3...4: return L("Coder")
        case 5...7: return L("Debugger")
        case 8...11: return L("Architect")
        case 12...16: return L("Wizard")
        default: return L("Legend")
        }
    }

    var last7Days: [DayStat] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        return (0..<7).reversed().compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            let key = Self.dayFormatter.string(from: date)
            let label = Self.shortWeekdayFormatter.string(from: date).uppercased()
            let count = snapshot.dailyFocusCounts[key] ?? 0
            return DayStat(id: key, label: label, count: count, isToday: offset == 0)
        }
    }

    func reloadFromPreferences() {
        if let data = Preferences.mascotProgressData,
           let decoded = try? JSONDecoder().decode(Snapshot.self, from: data) {
            snapshot = decoded
        } else {
            snapshot = Snapshot()
        }
    }

    func recordPomodoroFocus() {
        let todayKey = Self.dayFormatter.string(from: Date())
        updateStreak(for: todayKey)
        snapshot.pomodorosCompleted += 1
        snapshot.totalXP += 30
        snapshot.dailyFocusCounts[todayKey, default: 0] += 1
        pruneOldDays()
        persist()
    }

    func recordReminderCompleted() {
        let todayKey = Self.dayFormatter.string(from: Date())
        updateStreak(for: todayKey)
        snapshot.remindersCompleted += 1
        snapshot.totalXP += 15
        persist()
    }

    func recordCodingSession() {
        let now = Date()
        guard now.timeIntervalSince(lastCodingRewardAt) >= 120 else { return }
        lastCodingRewardAt = now
        let todayKey = Self.dayFormatter.string(from: now)
        updateStreak(for: todayKey)
        snapshot.codingSessions += 1
        snapshot.totalXP += 10
        persist()
    }

    private func updateStreak(for todayKey: String) {
        if snapshot.lastActiveDay == todayKey {
            if snapshot.currentStreakDays == 0 { snapshot.currentStreakDays = 1 }
            return
        }
        if let prevKey = snapshot.lastActiveDay,
           let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: Date()),
           Self.dayFormatter.string(from: yesterday) == prevKey {
            snapshot.currentStreakDays += 1
        } else {
            snapshot.currentStreakDays = 1
        }
        snapshot.lastActiveDay = todayKey
    }

    private func pruneOldDays() {
        guard let cutoffDate = Calendar.current.date(byAdding: .day, value: -35, to: Date()) else { return }
        let cutoffKey = Self.dayFormatter.string(from: cutoffDate)
        snapshot.dailyFocusCounts = snapshot.dailyFocusCounts.filter { $0.key >= cutoffKey }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(snapshot) {
            Preferences.mascotProgressData = data
        }
    }
}

// MARK: - Perfis Salvos ("Meus Looks") e Backup JSON

struct SavedMascotLook: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    var name: String
    var appearance: MascotAppearance

    init(id: UUID = UUID(), name: String, appearance: MascotAppearance) {
        self.id = id
        self.name = name
        self.appearance = appearance
    }
}

struct SettingsBackupPayload: Codable {
    var schemaVersion: Int = 1
    var exportedAt: Date
    var appearance: MascotAppearance
    var savedLooks: [SavedMascotLook]
    var stayStill: Bool
    var mascotScale: String
    var walkSpeed: String
    var sitOnActiveWindow: Bool
    var hangDuration: TimeInterval
    var hardwareReactions: Bool
    var sleepIdleMinutes: Int
    var musicMode: Bool
    var mascotSounds: Bool
    var pomodoroFocusMinutes: Int
    var pomodoroBreakMinutes: Int
    var distractionGuardEnabled: Bool
    var distractionAppsRaw: String
    var hotKeys: [String: HotKeyBinding]
    var reminders: [MascotReminder]
    var reminderDefaultMinutes: Int
    var reminderSnoozeMinutes: Int
    var reminderNotifySystem: Bool
    var progress: MascotProgressStore.Snapshot?
}

@MainActor
enum SettingsBackupManager {
    enum ResultState: Equatable {
        case cancelled
        case exported(String)
        case imported(String)
        case failed(String)
    }

    static func captureCurrent() -> SettingsBackupPayload {
        let reminders: [MascotReminder] = {
            guard let data = Preferences.mascotRemindersData,
                  let decoded = try? JSONDecoder().decode([MascotReminder].self, from: data) else {
                return []
            }
            return decoded
        }()
        let progress: MascotProgressStore.Snapshot? = {
            guard let data = Preferences.mascotProgressData,
                  let decoded = try? JSONDecoder().decode(MascotProgressStore.Snapshot.self, from: data) else {
                return nil
            }
            return decoded
        }()

        return SettingsBackupPayload(
            exportedAt: Date(),
            appearance: Preferences.mascotAppearance,
            savedLooks: Preferences.savedMascotLooks,
            stayStill: Preferences.desktopPetStayStill,
            mascotScale: Preferences.mascotScale.rawValue,
            walkSpeed: Preferences.mascotWalkSpeed.rawValue,
            sitOnActiveWindow: Preferences.mascotSitOnActiveWindow,
            hangDuration: Preferences.desktopPetHangDuration,
            hardwareReactions: Preferences.mascotHardwareReactions,
            sleepIdleMinutes: Preferences.mascotSleepIdleMinutes,
            musicMode: Preferences.mascotMusicMode,
            mascotSounds: Preferences.mascotSoundsEnabled,
            pomodoroFocusMinutes: Preferences.pomodoroFocusMinutes,
            pomodoroBreakMinutes: Preferences.pomodoroBreakMinutes,
            distractionGuardEnabled: Preferences.distractionGuardEnabled,
            distractionAppsRaw: Preferences.distractionAppsRaw,
            hotKeys: Preferences.allHotKeyBindingsForBackup,
            reminders: reminders,
            reminderDefaultMinutes: Preferences.reminderDefaultMinutes,
            reminderSnoozeMinutes: Preferences.reminderSnoozeMinutes,
            reminderNotifySystem: Preferences.reminderNotifySystem,
            progress: progress
        )
    }

    static func apply(_ payload: SettingsBackupPayload) {
        Preferences.mascotAppearance = payload.appearance
        Preferences.savedMascotLooks = payload.savedLooks
        Preferences.desktopPetStayStill = payload.stayStill
        if let scale = MascotScale(rawValue: payload.mascotScale) {
            Preferences.mascotScale = scale
        }
        if let speed = MascotWalkSpeed(rawValue: payload.walkSpeed) {
            Preferences.mascotWalkSpeed = speed
        }
        Preferences.mascotSitOnActiveWindow = payload.sitOnActiveWindow
        Preferences.desktopPetHangDuration = payload.hangDuration
        Preferences.mascotHardwareReactions = payload.hardwareReactions
        Preferences.mascotSleepIdleMinutes = payload.sleepIdleMinutes
        Preferences.mascotMusicMode = payload.musicMode
        Preferences.mascotSoundsEnabled = payload.mascotSounds
        Preferences.pomodoroFocusMinutes = payload.pomodoroFocusMinutes
        Preferences.pomodoroBreakMinutes = payload.pomodoroBreakMinutes
        Preferences.distractionGuardEnabled = payload.distractionGuardEnabled
        Preferences.distractionAppsRaw = payload.distractionAppsRaw
        Preferences.allHotKeyBindingsForBackup = payload.hotKeys
        Preferences.reminderDefaultMinutes = payload.reminderDefaultMinutes
        Preferences.reminderSnoozeMinutes = payload.reminderSnoozeMinutes
        Preferences.reminderNotifySystem = payload.reminderNotifySystem

        if let reminderData = try? JSONEncoder().encode(payload.reminders) {
            Preferences.mascotRemindersData = reminderData
        }
        if let progress = payload.progress,
           let progressData = try? JSONEncoder().encode(progress) {
            Preferences.mascotProgressData = progressData
        }
    }

    static func exportWithPanel() -> ResultState {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "ClaudeStatusBar-backup.json"
        panel.title = L("Export settings backup")

        guard panel.runModal() == .OK, let url = panel.url else {
            return .cancelled
        }

        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(captureCurrent())
            try data.write(to: url, options: .atomic)
            return .exported(url.lastPathComponent)
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    static func importWithPanel() -> ResultState {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.title = L("Import settings backup")

        guard panel.runModal() == .OK, let url = panel.url else {
            return .cancelled
        }

        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let payload = try decoder.decode(SettingsBackupPayload.self, from: data)
            apply(payload)
            return .imported(url.lastPathComponent)
        } catch {
            return .failed(error.localizedDescription)
        }
    }
}
