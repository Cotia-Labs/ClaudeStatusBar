import AppKit
import Foundation

/// How the gauge draws itself in the menu bar.
enum MenuBarStyle: String, CaseIterable {
    /// The filling ring (default).
    case ring
    /// Ring plus the percentage in text.
    case ringPercent
    /// Percentage only, no ring — the narrowest option that still shows a number.
    case percent
    /// A single colored dot: the quietest way to keep the icon reachable.
    case dot

    var title: String {
        switch self {
        case .ring: return L("Ring")
        case .ringPercent: return L("Ring + percentage")
        case .percent: return L("Percentage only")
        case .dot: return L("Dot")
        }
    }
}

/// Where the compact status surface lives on screen.
enum DisplayMode: String, CaseIterable {
    case menuBar
    case notch
    case sideDock

    var title: String {
        switch self {
        case .menuBar: return L("Menu bar")
        case .notch: return L("Notch")
        case .sideDock: return L("Side dock")
        }
    }
}

/// Qual borda da tela exibe o dock flutuante.
enum SideDockEdge: String, CaseIterable {
    case right
    case left
    case top
    case bottom

    var isHorizontal: Bool { self == .top || self == .bottom }

    var title: String {
        switch self {
        case .right: return L("Right edge")
        case .left: return L("Left edge")
        case .top: return L("Top center")
        case .bottom: return L("Bottom edge")
        }
    }

    var preferredPopoverEdge: NSRectEdge {
        switch self {
        case .right: return .minX
        case .left: return .maxX
        case .top: return .minY
        case .bottom: return .maxY
        }
    }
}

/// User-tunable settings, persisted in UserDefaults.
enum Preferences {
    private static let refreshKey = "refreshInterval"
    private static let notifyKey = "notifyOnChange"
    private static let showTextKey = "showTextInMenuBar"
    private static let styleKey = "menuBarStyle"
    private static let discreetKey = "discreetBelowPercent"
    private static let checkUpdatesKey = "checkForUpdates"
    private static let notifiedVersionKey = "lastNotifiedVersion"
    private static let notchKey = "showInNotch"
    private static let displayModeKey = "displayMode"
    private static let sideDockYKey = "sideDockYFraction"
    private static let sideDockXKey = "sideDockXFraction"
    private static let sideDockEdgeKey = "sideDockEdge"
    private static let sideDockScreenKey = "sideDockScreenName"
    private static let notchMemoryKey = "showMemoryInNotch"
    private static let antigravityKey = "showAntigravity"
    private static let desktopPetKey = "showDesktopPet"
    private static let desktopPetStayStillKey = "desktopPetStayStill"
    private static let desktopPetHangDurationKey = "desktopPetHangDuration"
    private static let desktopPetScreenKey = "desktopPetScreenName"
    private static let reminderDefaultMinutesKey = "mascotReminderDefaultMinutes"
    private static let reminderSnoozeMinutesKey = "mascotReminderSnoozeMinutes"
    private static let reminderNotifySystemKey = "mascotReminderNotifySystem"
    private static let mascotRemindersKey = "mascotRemindersData"
    private static let mascotSoundsEnabledKey = "mascotSoundsEnabled"
    private static let mascotHardwareReactionsKey = "mascotHardwareReactions"
    private static let mascotSleepIdleMinutesKey = "mascotSleepIdleMinutes"
    private static let pomodoroFocusMinutesKey = "pomodoroFocusMinutes"
    private static let pomodoroBreakMinutesKey = "pomodoroBreakMinutes"
    private static let globalHotKeyBindingsKey = "globalHotKeyBindings"
    private static let mascotScaleKey = "mascotScale"
    private static let mascotWalkSpeedKey = "mascotWalkSpeed"
    private static let mascotMusicModeKey = "mascotMusicMode"
    private static let distractionGuardEnabledKey = "distractionGuardEnabled"
    private static let distractionAppsRawKey = "distractionAppsRaw"
    private static let mascotSitOnActiveWindowKey = "mascotSitOnActiveWindow"
    private static let mascotProgressDataKey = "mascotProgressData"
    private static let mascotSavedLooksKey = "mascotSavedLooksData"
    private static let mascotBodyColorKey = "mascotBodyColor"
    private static let mascotHatKey = "mascotHat"
    private static let mascotHatColorKey = "mascotHatColor"
    private static let mascotEyewearKey = "mascotEyewear"
    private static let mascotExtraKey = "mascotExtra"

    /// The usage endpoint throttles aggressively, so a minute is the floor.
    static let refreshChoices: [TimeInterval] = [60, 300, 900, 1800]

    /// 0 disables the quiet mode; otherwise the gauge shrinks to a dim dot
    /// while the session sits below this percentage.
    static let discreetChoices: [Int] = [0, 25, 50, 75]

    /// Opções de tempo pendurado no topo antes do salto de paraquedas (0 = infinito).
    static let hangDurationChoices: [TimeInterval] = [15, 60, 300, 600, 900, 1800, 0]

    /// Opções padrão (em minutos) para checagem e soneca dos lembretes de atividade.
    static let reminderDefaultChoices: [Int] = [1, 5, 15, 30, 45, 60, 120]
    static let reminderSnoozeChoices: [Int] = [5, 10, 15, 30, 60]
    static let pomodoroFocusChoices: [Int] = [15, 25, 35, 50]
    static let pomodoroBreakChoices: [Int] = [5, 10, 15]

    static var refreshInterval: TimeInterval {
        get {
            let stored = UserDefaults.standard.double(forKey: refreshKey)
            return refreshChoices.contains(stored) ? stored : 300
        }
        set { UserDefaults.standard.set(newValue, forKey: refreshKey) }
    }

    static var notifyOnChange: Bool {
        get { UserDefaults.standard.object(forKey: notifyKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: notifyKey) }
    }

    /// Reads the pre-1.0.9 boolean once, so upgrading keeps the chosen look.
    static var menuBarStyle: MenuBarStyle {
        get {
            if let raw = UserDefaults.standard.string(forKey: styleKey),
               let style = MenuBarStyle(rawValue: raw) {
                return style
            }
            let legacyText = UserDefaults.standard.object(forKey: showTextKey) as? Bool ?? false
            return legacyText ? .ringPercent : .ring
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: styleKey) }
    }

    static var discreetBelowPercent: Int {
        get {
            let stored = UserDefaults.standard.integer(forKey: discreetKey)
            return discreetChoices.contains(stored) ? stored : 0
        }
        set { UserDefaults.standard.set(newValue, forKey: discreetKey) }
    }

    static var checkForUpdates: Bool {
        get { UserDefaults.standard.object(forKey: checkUpdatesKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: checkUpdatesKey) }
    }

    /// Última versão já anunciada, para não avisar da mesma release todo dia.
    static var lastNotifiedVersion: String? {
        get { UserDefaults.standard.string(forKey: notifiedVersionKey) }
        set { UserDefaults.standard.set(newValue, forKey: notifiedVersionKey) }
    }

    /// Onde o indicador principal aparece: barra de menus, notch ou lateral direita.
    /// Migra automaticamente a antiga preferência booleana `showInNotch`.
    static var displayMode: DisplayMode {
        get {
            if let raw = UserDefaults.standard.string(forKey: displayModeKey),
               let mode = DisplayMode(rawValue: raw) {
                return mode
            }
            return UserDefaults.standard.bool(forKey: notchKey) ? .notch : .menuBar
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: displayModeKey)
            UserDefaults.standard.set(newValue == .notch, forKey: notchKey)
        }
    }

    /// Posição vertical salva do dock lateral (0 = base, 1 = topo da área útil).
    static var sideDockYFraction: Double? {
        get { UserDefaults.standard.object(forKey: sideDockYKey) as? Double }
        set { UserDefaults.standard.set(newValue, forKey: sideDockYKey) }
    }

    /// Posição horizontal salva do dock no topo/base (0 = esquerda, 1 = direita).
    static var sideDockXFraction: Double? {
        get { UserDefaults.standard.object(forKey: sideDockXKey) as? Double }
        set { UserDefaults.standard.set(newValue, forKey: sideDockXKey) }
    }

    /// Borda em que o dock aparece (`right`, `left`, `top`, `bottom`).
    static var sideDockEdge: SideDockEdge {
        get {
            UserDefaults.standard.string(forKey: sideDockEdgeKey)
                .flatMap(SideDockEdge.init(rawValue:)) ?? .right
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: sideDockEdgeKey) }
    }

    /// Nome do monitor escolhido pelo usuário para o dock lateral de consumo.
    static var sideDockScreenName: String? {
        get { UserDefaults.standard.string(forKey: sideDockScreenKey) }
        set { UserDefaults.standard.set(newValue, forKey: sideDockScreenKey) }
    }

    /// Compatibilidade com leitores antigos.
    static var showInNotch: Bool {
        get { displayMode == .notch }
        set { displayMode = newValue ? .notch : .menuBar }
    }

    /// Ligado por padrão quando o notch está ativo: exibe o uso de memória do
    /// Mac na orelha esquerda do notch.
    static var showMemoryInNotch: Bool {
        get { UserDefaults.standard.object(forKey: notchMemoryKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: notchMemoryKey) }
    }

    /// Exibe as cotas do Google Antigravity (via `agy usage --json`) no painel
    /// e no card expandido do notch. Liga automaticamente quando o CLI `agy` já
    /// está instalado, podendo ser alternado no menu.
    static var showAntigravity: Bool {
        get { UserDefaults.standard.object(forKey: antigravityKey) as? Bool ?? AntigravityFetcher.isInstalled }
        set { UserDefaults.standard.set(newValue, forKey: antigravityKey) }
    }

    /// Mascote do Claude caminhando na base da tela. Ligado por padrão.
    static var showDesktopPet: Bool {
        get { UserDefaults.standard.object(forKey: desktopPetKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: desktopPetKey) }
    }

    /// Mantém o mascote parado em repouso em vez de caminhar pela tela.
    static var desktopPetStayStill: Bool {
        get { UserDefaults.standard.object(forKey: desktopPetStayStillKey) as? Bool ?? false }
        set { UserDefaults.standard.set(newValue, forKey: desktopPetStayStillKey) }
    }

    /// Segundos que o mascote fica grudado no topo antes da contagem e salto (padrão 10 min; 0 = nunca soltar).
    static var desktopPetHangDuration: TimeInterval {
        get {
            guard let stored = UserDefaults.standard.object(forKey: desktopPetHangDurationKey) as? Double,
                  stored >= 0 else {
                return 600
            }
            return stored
        }
        set { UserDefaults.standard.set(newValue, forKey: desktopPetHangDurationKey) }
    }

    /// Nome do monitor escolhido pelo usuário ao arrastar/soltar o mascote.
    static var desktopPetScreenName: String? {
        get { UserDefaults.standard.string(forKey: desktopPetScreenKey) }
        set { UserDefaults.standard.set(newValue, forKey: desktopPetScreenKey) }
    }

    /// Tempo padrão (em minutos) até o mascote perguntar se a tarefa terminou (padrão 30 min).
    static var reminderDefaultMinutes: Int {
        get {
            let stored = UserDefaults.standard.integer(forKey: reminderDefaultMinutesKey)
            return stored >= 1 ? stored : 30
        }
        set { UserDefaults.standard.set(max(1, newValue), forKey: reminderDefaultMinutesKey) }
    }

    /// Tempo (em minutos) até o mascote perguntar de novo quando o usuário ainda não terminou.
    static var reminderSnoozeMinutes: Int {
        get {
            let stored = UserDefaults.standard.integer(forKey: reminderSnoozeMinutesKey)
            return stored >= 1 ? stored : 15
        }
        set { UserDefaults.standard.set(max(1, newValue), forKey: reminderSnoozeMinutesKey) }
    }

    /// Envia também uma notificação nativa do macOS quando o lembrete vence.
    static var reminderNotifySystem: Bool {
        get { UserDefaults.standard.object(forKey: reminderNotifySystemKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: reminderNotifySystemKey) }
    }

    /// Lista persistida de lembretes de atividade do mascote.
    static var mascotRemindersData: Data? {
        get { UserDefaults.standard.data(forKey: mascotRemindersKey) }
        set { UserDefaults.standard.set(newValue, forKey: mascotRemindersKey) }
    }

    /// Efeitos sonoros sutis do sistema para eventos do mascote e Pomodoro.
    static var mascotSoundsEnabled: Bool {
        get { UserDefaults.standard.object(forKey: mascotSoundsEnabledKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: mascotSoundsEnabledKey) }
    }

    /// Reações vivas do mascote ao hardware (CPU quente/suando, bateria baixa, soneca).
    static var mascotHardwareReactions: Bool {
        get { UserDefaults.standard.object(forKey: mascotHardwareReactionsKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: mascotHardwareReactionsKey) }
    }

    /// Minutos de inatividade até o mascote tirar uma soneca `Zzz` (0 desativa).
    static var mascotSleepIdleMinutes: Int {
        get {
            guard let stored = UserDefaults.standard.object(forKey: mascotSleepIdleMinutesKey) as? Int else {
                return 15
            }
            return max(0, stored)
        }
        set { UserDefaults.standard.set(max(0, newValue), forKey: mascotSleepIdleMinutesKey) }
    }

    /// Duração do foco Pomodoro em minutos (padrão 25 min).
    static var pomodoroFocusMinutes: Int {
        get {
            let stored = UserDefaults.standard.integer(forKey: pomodoroFocusMinutesKey)
            return stored >= 1 ? stored : 25
        }
        set { UserDefaults.standard.set(max(1, newValue), forKey: pomodoroFocusMinutesKey) }
    }

    /// Duração da pausa Pomodoro em minutos (padrão 5 min).
    static var pomodoroBreakMinutes: Int {
        get {
            let stored = UserDefaults.standard.integer(forKey: pomodoroBreakMinutesKey)
            return stored >= 1 ? stored : 5
        }
        set { UserDefaults.standard.set(max(1, newValue), forKey: pomodoroBreakMinutesKey) }
    }

    /// Atalhos globais de teclado persistidos por ação (`HotKeyAction.rawValue` → `HotKeyBinding`).
    private static var allHotKeyBindings: [String: HotKeyBinding] {
        get {
            guard let data = UserDefaults.standard.data(forKey: globalHotKeyBindingsKey),
                  let decoded = try? JSONDecoder().decode([String: HotKeyBinding].self, from: data) else {
                return [:]
            }
            return decoded
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(data, forKey: globalHotKeyBindingsKey)
            }
        }
    }

    static func hotKeyBinding(for action: HotKeyAction) -> HotKeyBinding {
        allHotKeyBindings[action.rawValue] ?? action.defaultBinding
    }

    static func setHotKeyBinding(_ binding: HotKeyBinding, for action: HotKeyAction) {
        var map = allHotKeyBindings
        map[action.rawValue] = binding
        allHotKeyBindings = map
    }

    static func resetHotKeyBindings() {
        UserDefaults.standard.removeObject(forKey: globalHotKeyBindingsKey)
    }

    static var allHotKeyBindingsForBackup: [String: HotKeyBinding] {
        get { allHotKeyBindings }
        set { allHotKeyBindings = newValue }
    }

    /// Escala visual do mascote na tela (Pequeno / Normal / Grande).
    static var mascotScale: MascotScale {
        get {
            UserDefaults.standard.string(forKey: mascotScaleKey)
                .flatMap(MascotScale.init(rawValue:)) ?? .normal
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: mascotScaleKey) }
    }

    /// Velocidade de caminhada do mascote pela tela.
    static var mascotWalkSpeed: MascotWalkSpeed {
        get {
            UserDefaults.standard.string(forKey: mascotWalkSpeedKey)
                .flatMap(MascotWalkSpeed.init(rawValue:)) ?? .normal
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: mascotWalkSpeedKey) }
    }

    /// Faz o mascote dançar com fones quando Spotify ou Apple Music está tocando.
    static var mascotMusicMode: Bool {
        get { UserDefaults.standard.object(forKey: mascotMusicModeKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: mascotMusicModeKey) }
    }

    /// Alerta quando um app da lista de distrações é aberto durante o modo foco Pomodoro.
    static var distractionGuardEnabled: Bool {
        get { UserDefaults.standard.object(forKey: distractionGuardEnabledKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: distractionGuardEnabledKey) }
    }

    static var distractionAppsRaw: String {
        get {
            UserDefaults.standard.string(forKey: distractionAppsRawKey)
                ?? "Discord, Slack, WhatsApp, Telegram, Messages, TV"
        }
        set { UserDefaults.standard.set(newValue, forKey: distractionAppsRawKey) }
    }

    static var distractionAppsList: [String] {
        distractionAppsRaw
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// Permite que o mascote pule e sente na borda superior da janela em foco (usa Accessibility).
    static var mascotSitOnActiveWindow: Bool {
        get { UserDefaults.standard.object(forKey: mascotSitOnActiveWindowKey) as? Bool ?? false }
        set { UserDefaults.standard.set(newValue, forKey: mascotSitOnActiveWindowKey) }
    }

    static var mascotProgressData: Data? {
        get { UserDefaults.standard.data(forKey: mascotProgressDataKey) }
        set { UserDefaults.standard.set(newValue, forKey: mascotProgressDataKey) }
    }

    static var savedMascotLooks: [SavedMascotLook] {
        get {
            guard let data = UserDefaults.standard.data(forKey: mascotSavedLooksKey),
                  let decoded = try? JSONDecoder().decode([SavedMascotLook].self, from: data) else {
                return []
            }
            return decoded
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(data, forKey: mascotSavedLooksKey)
            }
        }
    }

    /// Personalização salva do mascote (cor do corpo, chapéu/acessório e óculos).
    static var mascotAppearance: MascotAppearance {
        get {
            let body = UserDefaults.standard.string(forKey: mascotBodyColorKey)
                .flatMap(MascotColorPreset.init(rawValue:)) ?? .claudeOrange
            let hat = UserDefaults.standard.string(forKey: mascotHatKey)
                .flatMap(MascotHat.init(rawValue:)) ?? .none
            let hatColor = UserDefaults.standard.string(forKey: mascotHatColorKey)
                .flatMap(MascotAccessoryColor.init(rawValue:)) ?? .royalBlue
            let eyewear = UserDefaults.standard.string(forKey: mascotEyewearKey)
                .flatMap(MascotEyewear.init(rawValue:)) ?? .none
            let extra = UserDefaults.standard.string(forKey: mascotExtraKey)
                .flatMap(MascotExtra.init(rawValue:)) ?? .none
            return MascotAppearance(bodyColor: body, hat: hat, hatColor: hatColor, eyewear: eyewear, extra: extra)
        }
        set {
            UserDefaults.standard.set(newValue.bodyColor.rawValue, forKey: mascotBodyColorKey)
            UserDefaults.standard.set(newValue.hat.rawValue, forKey: mascotHatKey)
            UserDefaults.standard.set(newValue.hatColor.rawValue, forKey: mascotHatColorKey)
            UserDefaults.standard.set(newValue.eyewear.rawValue, forKey: mascotEyewearKey)
            UserDefaults.standard.set(newValue.extra.rawValue, forKey: mascotExtraKey)
        }
    }

    /// Follows the system setting; when on, the gauge snaps instead of easing,
    /// stops pulsing, and the panel drops its spring animations.
    @MainActor
    static var reduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }
}
