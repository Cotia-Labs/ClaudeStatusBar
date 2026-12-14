import AppKit
import Darwin
import Foundation

extension Notification.Name {
    static let claudeHookEvent = Notification.Name("com.cotialabs.ClaudeStatusBar.hookEvent")
}

/// Payload enxuto enviado pelo comando `--hook <Evento>` ao app via
/// `DistributedNotificationCenter`, sem vazar dados sensíveis.
struct ClaudeHookPayload: Codable, Sendable {
    let event: String
    let sessionId: String?
    let toolName: String?
    let summary: String?
    let agentId: String?
    let agentType: String?
    let timestamp: TimeInterval
}

// MARK: - Subcomando `--hook <Evento>` (executado pelos Hooks do Claude Code)

enum ClaudeHookCLI {
    /// Lê o JSON enviado pelo Claude Code no `stdin`, resume os campos úteis
    /// e notifica o app em execução instantaneamente.
    static func handle(eventName: String) {
        var stdinData = Data()
        if isatty(STDIN_FILENO) == 0 {
            stdinData = FileHandle.standardInput.readDataToEndOfFile()
        }

        let json = (try? JSONSerialization.jsonObject(with: stdinData)) as? [String: Any] ?? [:]
        let sessionId = json["session_id"] as? String
        let toolName = json["tool_name"] as? String
        let agentId = json["agent_id"] as? String
        let agentType = (json["agent_type"] as? String)
            ?? ((json["tool_input"] as? [String: Any])?["subagent_type"] as? String)
        let summary = extractSummary(event: eventName, toolName: toolName, json: json)

        let payload = ClaudeHookPayload(
            event: eventName,
            sessionId: sessionId,
            toolName: toolName,
            summary: summary,
            agentId: agentId,
            agentType: agentType,
            timestamp: Date().timeIntervalSince1970
        )

        guard let encoded = try? JSONEncoder().encode(payload),
              let jsonString = String(data: encoded, encoding: .utf8) else {
            return
        }

        DistributedNotificationCenter.default().postNotificationName(
            .claudeHookEvent,
            object: nil,
            userInfo: ["payload": jsonString],
            deliverImmediately: true
        )
    }

    private static func extractSummary(event: String, toolName: String?, json: [String: Any]) -> String? {
        let input = json["tool_input"] as? [String: Any]

        if toolName == "AskUserQuestion",
           let questions = input?["questions"] as? [[String: Any]],
           let first = questions.first?["question"] as? String {
            return truncate(first, max: 160)
        }

        if event == "Notification" || event == "PermissionRequest" {
            if let message = json["message"] as? String, !message.isEmpty {
                return truncate(message, max: 160)
            }
            if let tool = toolName {
                if let command = input?["command"] as? String, !command.isEmpty {
                    let firstLine = command.split(separator: "\n", maxSplits: 1).first.map(String.init) ?? command
                    return "\(tool): \(truncate(firstLine, max: 72))"
                }
                if let path = input?["file_path"] as? String {
                    let name = URL(fileURLWithPath: path).lastPathComponent
                    return "\(tool): \(name)"
                }
                return tool
            }
        }

        if let path = input?["file_path"] as? String, !path.isEmpty {
            return URL(fileURLWithPath: path).lastPathComponent
        }
        if let command = input?["command"] as? String, !command.isEmpty {
            let firstLine = command.split(separator: "\n", maxSplits: 1).first.map(String.init) ?? command
            return truncate(firstLine, max: 48)
        }
        if let pattern = input?["pattern"] as? String, !pattern.isEmpty {
            return truncate(pattern, max: 40)
        }
        if let description = input?["description"] as? String, !description.isEmpty {
            return truncate(description, max: 48)
        }
        if let notificationType = json["notification_type"] as? String, !notificationType.isEmpty {
            return notificationType
        }
        return nil
    }

    private static func truncate(_ text: String, max limit: Int) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > limit else { return trimmed }
        return String(trimmed.prefix(limit - 1)) + "…"
    }
}

// MARK: - Monitor de Atividade do Claude Code (no app)

struct MascotStatusInfo: Equatable, Sendable {
    enum AccentKind: Equatable, Sendable {
        case claude
        case mint
        case sky
        case amber
    }

    let action: String
    let detail: String?
    let symbol: String
    let accentKind: AccentKind
    let startedAt: Date
    let showTimer: Bool

    init(action: String,
         detail: String? = nil,
         symbol: String,
         accentKind: AccentKind = .claude,
         startedAt: Date = Date(),
         showTimer: Bool = true) {
        self.action = action
        self.detail = detail
        self.symbol = symbol
        self.accentKind = accentKind
        self.startedAt = startedAt
        self.showTimer = showTimer
    }
}

struct MascotPopup: Identifiable, Equatable {
    enum Kind: Equatable {
        case question
        case permission
    }

    let id: UUID
    let kind: Kind
    let title: String
    let message: String
    let createdAt: Date
}

struct SubagentPet: Identifiable, Equatable {
    let id: String
    let label: String
    let style: SubagentBotStyle
    let spawnedAt: Date
}

@MainActor
final class ClaudeActivityMonitor: ObservableObject {
    @Published var activity: MascotActivity = .walking
    @Published var statusCaption: String?
    @Published var statusInfo: MascotStatusInfo?
    @Published var activePopup: MascotPopup?
    @Published var subagents: [SubagentPet] = []

    private var hookObserver: NSObjectProtocol?
    private var decayTimer: Timer?
    private var transientWork: DispatchWorkItem?
    private var lastEventDate = Date.distantPast
    private var subagentCounter = 0

    init() {
        hookObserver = DistributedNotificationCenter.default().addObserver(
            forName: .claudeHookEvent,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let jsonString = notification.userInfo?["payload"] as? String,
                  let data = jsonString.data(using: .utf8),
                  let payload = try? JSONDecoder().decode(ClaudeHookPayload.self, from: data) else {
                return
            }
            MainActor.assumeIsolated {
                self?.handle(payload)
            }
        }
    }

    private func ensureDecayTimer() {
        guard decayTimer == nil else { return }
        decayTimer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.pruneStaleState() }
        }
        decayTimer?.tolerance = 2
    }

    deinit {
        if let hookObserver {
            DistributedNotificationCenter.default().removeObserver(hookObserver)
        }
        decayTimer?.invalidate()
    }

    // MARK: Processamento de eventos

    func handle(_ payload: ClaudeHookPayload) {
        lastEventDate = Date()
        transientWork?.cancel()
        transientWork = nil

        switch payload.event {
        case "SessionStart":
            clearStatus()
            activity = .walking

        case "UserPromptSubmit":
            activePopup = nil
            activity = .thinking
            setStatus(action: L("Thinking"),
                      detail: L("Analyzing prompt…"),
                      symbol: "sparkles",
                      accent: .amber)

        case "PreToolUse":
            handleToolUse(toolName: payload.toolName, summary: payload.summary)

        case "PostToolUse":
            if payload.toolName == "AskUserQuestion" {
                activePopup = nil
                activity = .coding
                setStatus(action: L("Coding"),
                          detail: nil,
                          symbol: "chevron.left.forwardslash.chevron.right",
                          accent: .claude)
            }

        case "PermissionRequest":
            activity = .asking
            let message = payload.summary ?? L("Claude needs your permission to continue.")
            setStatus(action: L("Needs permission"),
                      detail: message,
                      symbol: "lock.shield.fill",
                      accent: .amber)
            activePopup = MascotPopup(
                id: UUID(),
                kind: .permission,
                title: L("Claude asks permission"),
                message: message,
                createdAt: Date()
            )

        case "Notification":
            let message = payload.summary ?? L("Claude is waiting for your input.")
            if message == "idle_prompt" || message == "permission_prompt" || message == "elicitation_dialog" {
                activity = .asking
                setStatus(action: L("Waiting for you"),
                          detail: nil,
                          symbol: "questionmark.bubble.fill",
                          accent: .amber)
                activePopup = MascotPopup(
                    id: UUID(),
                    kind: message == "permission_prompt" ? .permission : .question,
                    title: L("Claude is waiting"),
                    message: message == "permission_prompt"
                        ? L("Claude needs your permission in Terminal.")
                        : L("Claude has a question or prompt waiting for you."),
                    createdAt: Date()
                )
            } else {
                activity = .asking
                setStatus(action: L("Waiting for you"),
                          detail: message,
                          symbol: "questionmark.bubble.fill",
                          accent: .amber)
                activePopup = MascotPopup(
                    id: UUID(),
                    kind: .question,
                    title: L("Claude asks"),
                    message: message,
                    createdAt: Date()
                )
            }

        case "SubagentStart":
            spawnSubagent(id: payload.agentId, type: payload.agentType)

        case "SubagentStop":
            removeSubagent(id: payload.agentId)

        case "Stop":
            activePopup = nil
            subagents.removeAll()
            activity = .celebrating
            setStatus(action: L("Done!"),
                      detail: L("Ready for next task"),
                      symbol: "checkmark.circle.fill",
                      accent: .mint,
                      showTimer: false)
            scheduleReturnToWalk(after: 3.5)

        case "SessionEnd":
            activePopup = nil
            subagents.removeAll()
            clearStatus()
            activity = .walking

        default:
            break
        }
        if activity != .walking || !subagents.isEmpty || statusInfo != nil || activePopup != nil {
            ensureDecayTimer()
        }
    }

    private func handleToolUse(toolName: String?, summary: String?) {
        let tool = toolName ?? ""
        if tool == "AskUserQuestion" {
            activity = .asking
            setStatus(action: L("Has a question"),
                      detail: summary,
                      symbol: "questionmark.bubble.fill",
                      accent: .amber)
            activePopup = MascotPopup(
                id: UUID(),
                kind: .question,
                title: L("Claude asks"),
                message: summary ?? L("Claude is waiting for your answer."),
                createdAt: Date()
            )
            return
        }

        if tool == "Agent" || tool == "Task" {
            activity = .delegating
            setStatus(action: L("Delegating"),
                      detail: summary ?? L("Delegating task…"),
                      symbol: "wand.and.stars",
                      accent: .mint)
            return
        }

        if tool == "Bash" {
            activity = .coding
            setStatus(action: L("Running"),
                      detail: summary,
                      symbol: "terminal.fill",
                      accent: .claude)
            return
        }

        if ["Edit", "Write", "NotebookEdit"].contains(tool) {
            activity = .coding
            setStatus(action: L("Editing"),
                      detail: summary,
                      symbol: "chevron.left.forwardslash.chevron.right",
                      accent: .claude)
            return
        }

        if ["Read", "LS"].contains(tool) {
            activity = .reading
            setStatus(action: L("Reading"),
                      detail: summary,
                      symbol: "doc.text",
                      accent: .sky)
            return
        }

        if ["Grep", "Glob", "WebSearch", "WebFetch"].contains(tool) {
            activity = .reading
            setStatus(action: L("Searching"),
                      detail: summary,
                      symbol: "magnifyingglass",
                      accent: .sky)
            return
        }

        activity = .coding
        setStatus(action: tool.isEmpty ? L("Coding") : tool,
                  detail: summary,
                  symbol: "wrench.and.screwdriver.fill",
                  accent: .claude)
    }

    private func spawnSubagent(id: String?, type: String?) {
        let agentId = (id?.isEmpty == false) ? id! : "sub-\(UUID().uuidString.prefix(6))"
        if !subagents.contains(where: { $0.id == agentId }) {
            let style: SubagentBotStyle = (subagentCounter % 2 == 0) ? .cyanBot : .crtBot
            subagentCounter += 1
            let rawLabel = (type?.isEmpty == false) ? type! : L("Agent")
            let shortLabel = String(rawLabel.prefix(14))
            if subagents.count >= 4 {
                subagents.removeFirst()
            }
            subagents.append(SubagentPet(id: agentId, label: shortLabel, style: style, spawnedAt: Date()))
        }

        activity = .delegating
        setStatus(action: L("Delegating"),
                  detail: L("Spawning %@…", type ?? L("agent")),
                  symbol: "wand.and.stars",
                  accent: .mint)
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.activity == .delegating else { return }
            self.activity = .coding
            if self.subagents.isEmpty {
                self.clearStatus()
            } else {
                self.setStatus(action: L("Coding"),
                               detail: L("%d active agents", self.subagents.count),
                               symbol: "cpu",
                               accent: .mint)
            }
        }
        transientWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0, execute: work)
    }

    private func removeSubagent(id: String?) {
        if let id, let index = subagents.firstIndex(where: { $0.id == id }) {
            subagents.remove(at: index)
        } else if !subagents.isEmpty {
            subagents.removeFirst()
        }
        if subagents.isEmpty && activity == .delegating {
            activity = .coding
        }
        if subagents.isEmpty {
            clearStatus()
        } else {
            setStatus(action: L("Coding"),
                      detail: L("%d active agents", subagents.count),
                      symbol: "cpu",
                      accent: .mint)
        }
    }

    private func scheduleReturnToWalk(after delay: TimeInterval) {
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.activity == .celebrating else { return }
            self.activity = .walking
            self.clearStatus()
        }
        transientWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func pruneStaleState() {
        let now = Date()
        subagents.removeAll { now.timeIntervalSince($0.spawnedAt) > 600 }

        if now.timeIntervalSince(lastEventDate) > 45 {
            switch activity {
            case .coding, .reading, .thinking, .delegating:
                if subagents.isEmpty {
                    activity = .walking
                    clearStatus()
                }
            case .idle, .walking, .asking, .parachuting, .celebrating, .hanging, .sitting, .angry, .sweating, .lowBattery, .sleeping, .petting, .dizzy, .focusing, .shooting, .dancing:
                break
            }
        }

        if subagents.isEmpty && activity == .walking && statusInfo == nil && activePopup == nil {
            decayTimer?.invalidate()
            decayTimer = nil
        }
    }

    func setStatus(action: String,
                   detail: String?,
                   symbol: String,
                   accent: MascotStatusInfo.AccentKind,
                   showTimer: Bool = true) {
        let started = (statusInfo?.action == action && statusInfo?.detail == detail)
            ? (statusInfo?.startedAt ?? Date())
            : Date()
        statusCaption = detail ?? action
        statusInfo = MascotStatusInfo(
            action: action,
            detail: detail,
            symbol: symbol,
            accentKind: accent,
            startedAt: started,
            showTimer: showTimer
        )
    }

    func clearStatus() {
        statusCaption = nil
        statusInfo = nil
    }

    // MARK: Ações de interface e demonstrações

    func dismissPopup() {
        activePopup = nil
        if activity == .asking {
            activity = .walking
            clearStatus()
        }
    }

    func focusClaudeHostApp() {
        let bundleMatches = [
            "com.apple.Terminal",
            "com.googlecode.iterm2",
            "dev.warp.Warp-Stable",
            "com.mitchellh.ghostty",
            "net.kovidgoyal.kitty",
            "org.alacritty",
            "com.github.wez.wezterm",
            "com.microsoft.VSCode",
            "com.todesktop.230313mzl4w4u92", // Cursor
            "com.codeium.windsurf",
            "dev.zed.Zed"
        ]
        let nameKeywords = ["Antigravity", "Terminal", "iTerm", "Warp", "Ghostty", "Cursor", "Code", "Zed", "Windsurf"]

        let running = NSWorkspace.shared.runningApplications.filter { !$0.isTerminated && $0.activationPolicy == .regular }
        let target = running.first { app in
            if let bid = app.bundleIdentifier, bundleMatches.contains(bid) { return true }
            if let name = app.localizedName, nameKeywords.contains(where: { name.localizedCaseInsensitiveContains($0) }) {
                return true
            }
            return false
        }
        target?.activate(options: [.activateIgnoringOtherApps])
        dismissPopup()
    }

    func demoCoding() {
        lastEventDate = Date()
        activePopup = nil
        activity = .coding
        setStatus(action: L("Editing"),
                  detail: "NotchOverlay.swift",
                  symbol: "chevron.left.forwardslash.chevron.right",
                  accent: .claude)
    }

    func demoQuestion() {
        lastEventDate = Date()
        activity = .asking
        setStatus(action: L("Has a question"),
                  detail: nil,
                  symbol: "questionmark.bubble.fill",
                  accent: .amber)
        activePopup = MascotPopup(
            id: UUID(),
            kind: .question,
            title: L("Claude asks"),
            message: L("Should I apply the changes and run the tests now?"),
            createdAt: Date()
        )
    }

    func demoSubagent() {
        lastEventDate = Date()
        let demoId = "demo-\(subagentCounter + 1)"
        let types = ["Explore", "Plan", "Reviewer"]
        let picked = types[subagentCounter % types.count]
        spawnSubagent(id: demoId, type: picked)

        // Remove automaticamente o subagente de demonstração depois de 9 s.
        DispatchQueue.main.asyncAfter(deadline: .now() + 9) { [weak self] in
            self?.removeSubagent(id: demoId)
        }
    }

    func demoCelebrate() {
        lastEventDate = Date()
        activePopup = nil
        activity = .celebrating
        setStatus(action: L("Done!"),
                  detail: L("Ready for next task"),
                  symbol: "checkmark.circle.fill",
                  accent: .mint,
                  showTimer: false)
        scheduleReturnToWalk(after: 4.0)
    }

    func demoIdle() {
        activePopup = nil
        subagents.removeAll()
        clearStatus()
        activity = .walking
    }
}

// MARK: - Instalador seguro de Hooks no ~/.claude/settings.json

enum ClaudeHooksInstaller {
    private static let eventNames = [
        "SessionStart",
        "UserPromptSubmit",
        "PreToolUse",
        "PostToolUse",
        "SubagentStart",
        "SubagentStop",
        "Notification",
        "PermissionRequest",
        "Stop",
        "SessionEnd"
    ]

    private static var settingsURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/settings.json")
    }

    /// Verifica se os hooks do ClaudeStatusBar estão presentes em `~/.claude/settings.json`.
    static var isInstalled: Bool {
        guard let root = readSettings(),
              let hooks = root["hooks"] as? [String: Any] else {
            return false
        }
        for (_, entriesAny) in hooks {
            guard let entries = entriesAny as? [[String: Any]] else { continue }
            for entry in entries where isOurEntry(entry) {
                return true
            }
        }
        return false
    }

    /// Adiciona os hooks de evento do app ao `~/.claude/settings.json`, mantendo
    /// intactas todas as chaves e hooks já existentes do usuário.
    static func install() throws {
        var root = readSettings() ?? [:]
        try backupIfExists()

        var hooks = root["hooks"] as? [String: Any] ?? [:]
        let execPath = Bundle.main.executablePath ?? ProcessInfo.processInfo.arguments[0]

        for event in eventNames {
            var entries = hooks[event] as? [[String: Any]] ?? []
            // Remove entradas antigas nossas (ex.: se o app mudou de pasta) antes de inserir.
            entries.removeAll { isOurEntry($0) }

            let command = "\"\(execPath)\" --hook \(event)"
            let newEntry: [String: Any] = [
                "matcher": "",
                "hooks": [
                    [
                        "type": "command",
                        "command": command,
                        "timeout": 5
                    ]
                ]
            ]
            entries.append(newEntry)
            hooks[event] = entries
        }

        root["hooks"] = hooks
        try writeSettings(root)
    }

    /// Remove apenas os hooks do ClaudeStatusBar, preservando todo o restante.
    static func uninstall() throws {
        guard var root = readSettings(),
              var hooks = root["hooks"] as? [String: Any] else {
            return
        }
        try backupIfExists()

        for (event, entriesAny) in hooks {
            guard var entries = entriesAny as? [[String: Any]] else { continue }
            entries.removeAll { isOurEntry($0) }
            if entries.isEmpty {
                hooks.removeValue(forKey: event)
            } else {
                hooks[event] = entries
            }
        }

        if hooks.isEmpty {
            root.removeValue(forKey: "hooks")
        } else {
            root["hooks"] = hooks
        }
        try writeSettings(root)
    }

    private static func isOurEntry(_ entry: [String: Any]) -> Bool {
        guard let inner = entry["hooks"] as? [[String: Any]] else { return false }
        return inner.contains { hook in
            guard let cmd = hook["command"] as? String else { return false }
            return cmd.contains("ClaudeStatusBar") && cmd.contains("--hook ")
        }
    }

    private static func readSettings() -> [String: Any]? {
        guard let data = try? Data(contentsOf: settingsURL),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return dict
    }

    private static func backupIfExists() throws {
        guard FileManager.default.fileExists(atPath: settingsURL.path) else { return }
        let backupURL = settingsURL.deletingLastPathComponent()
            .appendingPathComponent("settings.json.bak-claudestatusbar")
        if FileManager.default.fileExists(atPath: backupURL.path) {
            try FileManager.default.removeItem(at: backupURL)
        }
        try FileManager.default.copyItem(at: settingsURL, to: backupURL)
    }

    private static func writeSettings(_ root: [String: Any]) throws {
        let dir = settingsURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: settingsURL, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: settingsURL.path)
    }
}
