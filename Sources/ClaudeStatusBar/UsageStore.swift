import AppKit
import Combine

/// Single source of truth for the UI: polls usage + service status and
/// publishes the latest snapshot.
@MainActor
final class UsageStore: ObservableObject {
    @Published private(set) var usage: UsageSnapshot?
    @Published private(set) var usageError: String?
    /// Segunda conta (opcional): só aparece no painel, o ícone segue a principal.
    @Published private(set) var secondUsage: UsageSnapshot?
    @Published private(set) var secondError: String?
    /// Cotas do Google Antigravity (opcional, via `agy usage --json`).
    @Published private(set) var showAntigravity = Preferences.showAntigravity
    @Published private(set) var antigravity: AntigravityUsageSnapshot?
    @Published private(set) var antigravityError: String?
    /// Títulos do painel com duas contas; `nil` até a primeira resposta.
    @Published private(set) var email: String?
    @Published private(set) var secondEmail: String?
    @Published private(set) var status: StatusSummary?
    @Published private(set) var lastUpdate: Date?
    /// When the numbers on screen were actually fetched, as opposed to the
    /// last attempt. Drives the "dados de …" note when a refresh fails.
    @Published private(set) var lastGoodUpdate: Date?
    @Published private(set) var isRefreshing = false
    /// Versão mais nova já anunciada, seja pelo appcast do Sparkle ou pela
    /// API de releases do GitHub (fallback fora do bundle).
    /// Estimativa de ritmo de consumo (burn rate) na janela atual.
    struct BurnRateEstimate: Equatable {
        let percentPerHour: Double
        let secondsToLimit: TimeInterval?
        let willHitLimitBeforeReset: Bool
        let label: String
    }

    @Published private(set) var availableUpdate: AvailableUpdate?
    @Published private(set) var claudeBurnRate: BurnRateEstimate?
    @Published private(set) var antigravityBurnRate: BurnRateEstimate?

    /// `url` só existe no caminho legado: com Sparkle a instalação é in-place,
    /// não há página de download para abrir no navegador.
    struct AvailableUpdate: Equatable {
        let version: String
        let url: URL?
    }

    /// Shortest gap between two calls to the usage endpoint.
    private static let minimumSpacing: TimeInterval = 60
    private static let maximumBackoff: TimeInterval = 900

    private var nextAllowedFetch: Date?
    private var backoff: TimeInterval?

    private let usageFetcher = UsageFetcher()
    private let secondFetcher = UsageFetcher.login(AppLogin.second)
    private let antigravityFetcher = AntigravityFetcher()
    private let statusFetcher = StatusFetcher()
    private let notifier = Notifier()
    private let updateChecker = UpdateChecker()
    private let updater = Updater()
    private var timer: Timer?
    private var updateTimer: Timer?
    private var notifiedThresholds: Set<Int> = []
    private var lastWindowReset: Date?
    private var claudeSamples: [(date: Date, utilization: Double, resetsAt: Date?)] = []
    private var agySamples: [(date: Date, utilization: Double, resetsAt: Date?)] = []

    /// Utilization of the current session window, 0...1. Drives the gauge.
    var sessionFraction: Double { usage?.session?.fraction ?? 0 }

    var level: UsageLevel { UsageLevel(fraction: sessionFraction) }

    func start() {
        notifier.requestAuthorizationIfNeeded()
        refresh()
        rescheduleTimer()

        // Com Sparkle presente, ele é quem agenda a checagem e avisa o
        // usuário; a rota do GitHub só sobra para builds sem bundle.
        updater.onUpdateFound = { [weak self] version in
            self?.availableUpdate = AvailableUpdate(version: version, url: nil)
        }
        guard !updater.isAvailable else { return }

        checkForUpdates()
        // Uma vez por dia basta: o repositório é público, mas a API anônima do
        // GitHub dá 60 chamadas por hora por IP.
        updateTimer = Timer.scheduledTimer(withTimeInterval: 24 * 3600, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkForUpdates() }
        }
        updateTimer?.tolerance = 3600
    }

    /// Repassa o estado do menu "Verificar atualizações automaticamente".
    func applyUpdatePreference() {
        updater.applyPreference()
    }

    /// Dispara uma notificação nativa pelo delegate único do `UNUserNotificationCenter`.
    func sendNotification(title: String, body: String) {
        notifier.notify(title: title, body: body)
    }

    /// O que o item de menu e a faixa do painel disparam. Com Sparkle, abre a
    /// janela dele (que também instala); sem Sparkle, consulta a API do GitHub.
    func actOnUpdate() {
        if updater.isAvailable {
            updater.checkNow()
        } else if let url = availableUpdate?.url {
            NSWorkspace.shared.open(url)
        } else {
            checkForUpdates(manual: true)
        }
    }

    /// Caminho legado (sem bundle / sem appcast): consulta a última release.
    /// A checagem automática é silenciosa quando falha (offline, limite da
    /// API); `manual` avisa o resultado de qualquer jeito, inclusive quando já
    /// se está na versão mais nova.
    func checkForUpdates(manual: Bool = false) {
        guard manual || Preferences.checkForUpdates else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let checker = self.updateChecker
            guard let release = try? await checker.latest() else {
                if manual {
                    self.notifier.notify(title: L("Could not check for updates"),
                                         body: L("Try again in a few minutes."))
                }
                return
            }

            guard isVersion(release.version, newerThan: AppInfo.version) else {
                self.availableUpdate = nil
                if manual {
                    self.notifier.notify(title: L("%@ is up to date", AppInfo.displayName),
                                         body: L("You are already on version %@.", AppInfo.version))
                }
                return
            }

            self.availableUpdate = AvailableUpdate(version: release.version, url: release.htmlURL)
            // Sem isto, a mesma release voltaria a avisar a cada checagem.
            guard manual || Preferences.lastNotifiedVersion != release.version else { return }
            Preferences.lastNotifiedVersion = release.version
            self.notifier.notify(title: L("New version %@ available", release.version),
                                 body: L("You have %@. Click to download it.", AppInfo.version),
                                 link: release.htmlURL)
        }
    }

    func rescheduleTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: Preferences.refreshInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        timer?.tolerance = min(30, Preferences.refreshInterval * 0.1)
    }

    /// Refreshes, unless a call is in flight or we are inside the cooldown.
    /// Opening the popover calls this on every open, so the cooldown is what
    /// keeps the usage endpoint from throttling us.
    func refresh(force: Bool = false) {
        guard !isRefreshing else { return }
        // A manual refresh skips the plain cooldown, but never a 429 backoff.
        let respectsCooldown = !force || backoff != nil
        if respectsCooldown, let earliest = nextAllowedFetch, Date() < earliest { return }
        isRefreshing = true

        Task { @MainActor [weak self] in
            guard let self else { return }
            // Bound to locals first: Swift 5.10 rejects `async let` reading
            // captured properties directly from concurrent code.
            let fetcher = self.statusFetcher
            let main = self.usageFetcher
            let second = AppLogin.second.isSignedIn ? self.secondFetcher : nil
            let agy = Preferences.showAntigravity ? self.antigravityFetcher : nil
            async let usageResult = Self.fetchUsage(main)
            // ponytail: a segunda conta segue o cooldown/backoff da principal;
            // backoff próprio se ela começar a tomar 429 sozinha.
            async let secondResult: Result<UsageSnapshot, Error>? = second == nil ? nil : await Self.fetchUsage(second!)
            async let antigravityResult: Result<AntigravityUsageSnapshot, Error>? = agy == nil ? nil : await Self.fetchAntigravity(agy!)
            async let statusResult = try? fetcher.fetch()

            switch await usageResult {
            case .success(let snapshot):
                usageError = nil
                backoff = nil
                nextAllowedFetch = Date().addingTimeInterval(Self.minimumSpacing)
                handleThresholds(snapshot)
                usage = snapshot
                claudeBurnRate = recordSample(for: snapshot.session, into: &claudeSamples)
                lastGoodUpdate = Date()
            case .failure(let error):
                usageError = error.localizedDescription
                applyBackoff(for: error)
            }
            switch await secondResult {
            case .success(let snapshot): secondUsage = snapshot; secondError = nil
            case .failure(let error): secondError = error.localizedDescription
            case nil: secondUsage = nil; secondError = nil
            }
            switch await antigravityResult {
            case .success(let snapshot):
                antigravity = snapshot
                antigravityBurnRate = recordSample(for: snapshot.primarySession, into: &agySamples)
                antigravityError = nil
            case .failure(let error): antigravityError = error.localizedDescription
            case nil: antigravity = nil; antigravityError = nil
            }
            // ponytail: só relê depois de login/logout; trocar de conta no
            // Claude Code mantém o e-mail antigo até reabrir o app.
            if let second {
                if email == nil { email = await main.email() }
                if secondEmail == nil { secondEmail = await second.email() }
            }
            status = await statusResult
            lastUpdate = Date()
            isRefreshing = false
        }
    }

    /// Login ou logout: o erro anterior não vale mais, então busca já, sem
    /// esperar o cooldown de falha.
    func credentialsChanged() {
        backoff = nil
        nextAllowedFetch = nil
        if AppLogin.shared.isSignedIn == false { usage = nil }
        email = nil
        secondEmail = nil
        refresh(force: true)
    }

    /// Honors `Retry-After` when present, otherwise doubles the wait up to
    /// 15 minutes so a throttled account stops hammering the endpoint.
    private func applyBackoff(for error: Error) {
        var wait = Self.minimumSpacing
        if case UsageFetcher.FetchError.throttled(let retryAfter) = error {
            wait = retryAfter ?? min((backoff ?? Self.minimumSpacing) * 2, Self.maximumBackoff)
        }
        backoff = wait
        nextAllowedFetch = Date().addingTimeInterval(wait)
    }

    /// Alterna a leitura do Google Antigravity sem depender do cooldown do Claude.
    func antigravityPreferenceChanged() {
        showAntigravity = Preferences.showAntigravity
        guard showAntigravity else {
            antigravity = nil
            antigravityError = nil
            return
        }
        Task { @MainActor [weak self] in
            guard let self else { return }
            switch await Self.fetchAntigravity(self.antigravityFetcher) {
            case .success(let snapshot):
                self.antigravity = snapshot
                self.antigravityBurnRate = self.recordSample(for: snapshot.primarySession, into: &self.agySamples)
                self.antigravityError = nil
            case .failure(let error):
                self.antigravityError = error.localizedDescription
            }
        }
    }

    private func recordSample(
        for window: UsageWindow?,
        into buffer: inout [(date: Date, utilization: Double, resetsAt: Date?)]
    ) -> BurnRateEstimate? {
        guard let window else {
            buffer.removeAll()
            return nil
        }
        let now = Date()
        if let last = buffer.last,
           (last.resetsAt != window.resetsAt && (last.resetsAt != nil || window.resetsAt != nil))
            || window.utilization + 3 < last.utilization {
            buffer.removeAll()
        }
        buffer.append((now, window.utilization, window.resetsAt))
        let cutoff = now.addingTimeInterval(-3600)
        buffer.removeAll { $0.date < cutoff }

        guard buffer.count >= 2,
              let oldest = buffer.first,
              let newest = buffer.last else {
            return nil
        }
        let dt = newest.date.timeIntervalSince(oldest.date)
        let delta = newest.utilization - oldest.utilization
        guard dt >= 120, delta >= 0.5 else { return nil }

        let perHour = delta / (dt / 3600)
        guard perHour > 0.5 else { return nil }

        let remainingPct = max(0, 100 - newest.utilization)
        let secondsToLimit: TimeInterval? = remainingPct > 0 ? (remainingPct / perHour) * 3600 : 0
        var hitsBeforeReset = false
        if let resetsAt = window.resetsAt, let ttl = secondsToLimit {
            hitsBeforeReset = ttl < max(0, resetsAt.timeIntervalSince(now))
        }

        let label: String
        if let ttl = secondsToLimit, hitsBeforeReset, ttl > 0 {
            label = L("At this pace, 100%% in %@", Formatters.briefDuration(ttl))
        } else {
            label = L("~%d%%/h pace", Int(perHour.rounded()))
        }
        return BurnRateEstimate(
            percentPerHour: perHour,
            secondsToLimit: secondsToLimit,
            willHitLimitBeforeReset: hitsBeforeReset,
            label: label
        )
    }

    private static func fetchUsage(_ fetcher: UsageFetcher) async -> Result<UsageSnapshot, Error> {
        do { return .success(try await fetcher.fetch()) } catch { return .failure(error) }
    }

    private static func fetchAntigravity(_ fetcher: AntigravityFetcher) async -> Result<AntigravityUsageSnapshot, Error> {
        do { return .success(try await fetcher.fetch()) } catch { return .failure(error) }
    }

    /// Notifies once per threshold crossing, rearming when the window resets.
    private func handleThresholds(_ snapshot: UsageSnapshot) {
        guard let window = snapshot.mostConstrained else { return }
        if window.resetsAt != lastWindowReset {
            lastWindowReset = window.resetsAt
            notifiedThresholds.removeAll()
        }
        guard Preferences.notifyOnChange else { return }

        for threshold in [80, 95] where Int(window.utilization) >= threshold
            && !notifiedThresholds.contains(threshold) {
            notifiedThresholds.insert(threshold)
            notifier.notify(
                title: L("Claude usage at %d%%", Int(window.utilization)),
                body: window.resetsAt.map { L("Resets %@", Formatters.absolute(from: $0)) }
                    ?? L("Plan limit")
            )
        }
    }
}

enum Formatters {
    /// "2 h 46 min" — the countdown shown next to an open window.
    static func countdown(to date: Date, now: Date = Date()) -> String {
        briefDuration(max(0, date.timeIntervalSince(now)))
    }

    static func briefDuration(_ interval: TimeInterval) -> String {
        let remaining = max(0, interval)
        let hours = Int(remaining) / 3600
        let minutes = (Int(remaining) % 3600) / 60
        let seconds = Int(remaining) % 60
        if hours > 0 { return "\(hours) h \(minutes) min" }
        if minutes > 0 { return "\(minutes) min \(seconds) s" }
        return "\(seconds) s"
    }

    /// "sáb., 11:00" for resets further out than today.
    static func absolute(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.setLocalizedDateFormatFromTemplate(
            Calendar.current.isDateInToday(date) ? "HH:mm" : "EEE, HH:mm"
        )
        return formatter.string(from: date)
    }
}
