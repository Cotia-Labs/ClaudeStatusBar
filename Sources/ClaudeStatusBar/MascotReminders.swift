import AppKit
import SwiftUI

/// Tarefa ou atividade cadastrada para o mascote lembrar e perguntar ao usuário
/// se já foi concluída após o intervalo configurado.
struct MascotReminder: Identifiable, Codable, Equatable {
    let id: UUID
    var title: String
    let createdAt: Date
    var intervalMinutes: Int
    var nextCheckAt: Date
    var isCompleted: Bool
    var completedAt: Date?
    var checkCount: Int
    var isRecurring: Bool
    var completedCount: Int

    init(id: UUID,
         title: String,
         createdAt: Date,
         intervalMinutes: Int,
         nextCheckAt: Date,
         isCompleted: Bool,
         completedAt: Date?,
         checkCount: Int,
         isRecurring: Bool = false,
         completedCount: Int = 0) {
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.intervalMinutes = intervalMinutes
        self.nextCheckAt = nextCheckAt
        self.isCompleted = isCompleted
        self.completedAt = completedAt
        self.checkCount = checkCount
        self.isRecurring = isRecurring
        self.completedCount = completedCount
    }

    enum CodingKeys: String, CodingKey {
        case id, title, createdAt, intervalMinutes, nextCheckAt, isCompleted, completedAt, checkCount, isRecurring, completedCount
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        intervalMinutes = try c.decode(Int.self, forKey: .intervalMinutes)
        nextCheckAt = try c.decode(Date.self, forKey: .nextCheckAt)
        isCompleted = try c.decode(Bool.self, forKey: .isCompleted)
        completedAt = try c.decodeIfPresent(Date.self, forKey: .completedAt)
        checkCount = try c.decode(Int.self, forKey: .checkCount)
        isRecurring = try c.decodeIfPresent(Bool.self, forKey: .isRecurring) ?? false
        completedCount = try c.decodeIfPresent(Int.self, forKey: .completedCount) ?? 0
    }
}

/// Gerenciador persistente de lembretes do mascote com checagem por segundo,
/// soneca parametrizada e integração com o popup do mascote e notificações do macOS.
@MainActor
final class MascotReminderStore: ObservableObject {
    @Published private(set) var reminders: [MascotReminder] = []
    @Published var activePrompt: MascotReminder?

    var onReminderCompleted: (() -> Void)?
    var onSendSystemNotification: ((String, String) -> Void)?

    private var timer: Timer?

    init() {
        load()
        rescheduleTimer()
    }

    var pendingReminders: [MascotReminder] {
        reminders
            .filter { !$0.isCompleted }
            .sorted { $0.nextCheckAt < $1.nextCheckAt }
    }

    var completedReminders: [MascotReminder] {
        reminders
            .filter { $0.isCompleted }
            .sorted { ($0.completedAt ?? $0.createdAt) > ($1.completedAt ?? $1.createdAt) }
    }

    var pendingCount: Int {
        reminders.reduce(0) { $0 + ($1.isCompleted ? 0 : 1) }
    }

    /// Adiciona uma nova tarefa; `intervalMinutes` nil usa `Preferences.reminderDefaultMinutes` (padrão 30m).
    func add(title: String, intervalMinutes: Int? = nil, isRecurring: Bool = false) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let minutes = max(1, intervalMinutes ?? Preferences.reminderDefaultMinutes)
        let now = Date()
        let item = MascotReminder(
            id: UUID(),
            title: trimmed,
            createdAt: now,
            intervalMinutes: minutes,
            nextCheckAt: now.addingTimeInterval(TimeInterval(minutes) * 60),
            isCompleted: false,
            completedAt: nil,
            checkCount: 0,
            isRecurring: isRecurring,
            completedCount: 0
        )
        reminders.append(item)
        save()
        rescheduleTimer()
    }

    func markCompleted(_ id: UUID) {
        guard let index = reminders.firstIndex(where: { $0.id == id }) else { return }
        if reminders[index].isRecurring {
            let mins = max(1, reminders[index].intervalMinutes)
            reminders[index].completedCount += 1
            reminders[index].nextCheckAt = Date().addingTimeInterval(TimeInterval(mins) * 60)
        } else {
            reminders[index].isCompleted = true
            reminders[index].completedAt = Date()
        }
        if activePrompt?.id == id {
            activePrompt = nil
        }
        save()
        MascotSoundEffect.play(.complete)
        onReminderCompleted?()
        evaluateDueReminders()
    }

    func snooze(_ id: UUID, minutes: Int? = nil) {
        guard let index = reminders.firstIndex(where: { $0.id == id }) else { return }
        let snoozeMins = max(1, minutes ?? Preferences.reminderSnoozeMinutes)
        reminders[index].nextCheckAt = Date().addingTimeInterval(TimeInterval(snoozeMins) * 60)
        if activePrompt?.id == id {
            activePrompt = nil
        }
        save()
        rescheduleTimer()
    }

    func reopen(_ id: UUID) {
        guard let index = reminders.firstIndex(where: { $0.id == id }) else { return }
        let mins = max(1, reminders[index].intervalMinutes)
        reminders[index].isCompleted = false
        reminders[index].completedAt = nil
        reminders[index].nextCheckAt = Date().addingTimeInterval(TimeInterval(mins) * 60)
        save()
        rescheduleTimer()
    }

    func delete(_ id: UUID) {
        reminders.removeAll { $0.id == id }
        if activePrompt?.id == id {
            activePrompt = nil
        }
        save()
        rescheduleTimer()
    }

    func clearCompleted() {
        reminders.removeAll { $0.isCompleted }
        save()
        rescheduleTimer()
    }

    /// Dispara imediatamente a pergunta do mascote para uma tarefa pendente (ótimo para teste).
    func triggerCheckInNow(_ id: UUID) {
        guard let index = reminders.firstIndex(where: { $0.id == id }),
              !reminders[index].isCompleted else { return }
        reminders[index].checkCount += 1
        let item = reminders[index]
        save()
        activePrompt = item
        MascotSoundEffect.play(.reminder)
        if Preferences.reminderNotifySystem {
            onSendSystemNotification?(
                L("Activity reminder"),
                L("Did you finish “%@”?", item.title)
            )
        }
        rescheduleTimer()
    }

    func evaluateDueReminders(now: Date = Date()) {
        defer { rescheduleTimer() }
        guard activePrompt == nil else { return }
        guard let dueIndex = reminders.firstIndex(where: { !$0.isCompleted && $0.nextCheckAt <= now }) else {
            return
        }
        reminders[dueIndex].checkCount += 1
        let item = reminders[dueIndex]
        save()
        activePrompt = item
        MascotSoundEffect.play(.reminder)
        if Preferences.reminderNotifySystem {
            onSendSystemNotification?(
                L("Activity reminder"),
                L("Did you finish “%@”?", item.title)
            )
        }
    }

    private func rescheduleTimer() {
        timer?.invalidate()
        timer = nil
        guard activePrompt == nil else { return }
        guard let earliest = reminders
            .filter({ !$0.isCompleted })
            .map(\.nextCheckAt)
            .min() else {
            return
        }
        let delay = max(0.05, earliest.timeIntervalSinceNow)
        let scheduled = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.evaluateDueReminders() }
        }
        scheduled.tolerance = min(5.0, max(0.25, delay * 0.1))
        timer = scheduled
    }

    func reloadFromPreferences() {
        load()
        if let active = activePrompt, !reminders.contains(where: { $0.id == active.id }) {
            activePrompt = nil
        }
        rescheduleTimer()
    }

    private func load() {
        guard let data = Preferences.mascotRemindersData,
              let decoded = try? JSONDecoder().decode([MascotReminder].self, from: data) else {
            reminders = []
            return
        }
        reminders = decoded
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(reminders) else { return }
        Preferences.mascotRemindersData = data
    }
}

// MARK: - Janela Obsidian de Lembretes

@MainActor
final class MascotRemindersController: NSObject, NSWindowDelegate {
    private let store: MascotReminderStore
    private var window: NSWindow?

    init(store: MascotReminderStore) {
        self.store = store
        super.init()
    }

    func show() {
        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let view = MascotRemindersView(store: store)
        let controller = NSHostingController(rootView: view)
        let win = NSWindow(contentViewController: controller)
        win.title = L("Mascot reminders")
        win.styleMask = [.titled, .closable, .fullSizeContentView]
        win.titlebarAppearsTransparent = true
        win.titleVisibility = .hidden
        win.isMovableByWindowBackground = true
        win.isReleasedWhenClosed = false
        win.delegate = self
        win.appearance = NSAppearance(named: .darkAqua)
        win.backgroundColor = NSColor(red: 11 / 255, green: 12 / 255, blue: 14 / 255, alpha: 1)
        win.center()
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        window = win
    }

    func windowWillClose(_ notification: Notification) {
        window?.contentViewController = nil
        window = nil
    }
}

private struct MascotRemindersView: View {
    @ObservedObject var store: MascotReminderStore

    @State private var draftTitle = ""
    @State private var taskMinutes = Preferences.reminderDefaultMinutes
    @State private var isRecurring = false
    @State private var defaultMinutes = Preferences.reminderDefaultMinutes
    @State private var snoozeMinutes = Preferences.reminderSnoozeMinutes
    @State private var notifySystem = Preferences.reminderNotifySystem

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            header
            addTaskCard
            tasksCard
            if !store.completedReminders.isEmpty {
                completedCard
            }
            parametersCard
        }
        .padding(.top, 28)
        .padding(.horizontal, 14)
        .padding(.bottom, 14)
        .frame(width: 404)
        .background(
            ZStack {
                Color.obsidianSurface
                DotMatrixBackground(opacity: 0.08)
            }
        )
        .preferredColorScheme(.dark)
    }

    // MARK: Cabeçalho

    private var header: some View {
        HStack(spacing: 10) {
            CircularRingGauge(fraction: 1.0,
                              color: .memoryAmber,
                              size: 32,
                              lineWidth: 2.6) {
                Image(systemName: "bell.badge.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(L("Mascot reminders"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
                Text(subtitleText)
                    .font(.system(size: 10))
                    .foregroundColor(.white.opacity(0.48))
                    .lineLimit(1)
            }

            Spacer()
        }
    }

    private var subtitleText: String {
        let count = store.pendingCount
        if count == 0 { return L("No active tasks") }
        if count == 1 { return L("1 active task") }
        return L("%d active tasks", count)
    }

    // MARK: Adicionar nova atividade

    private var addTaskCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 7) {
                TextField(L("What are you working on?"), text: $draftTitle)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11.5))
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Color.black.opacity(0.42), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(Color.obsidianBorder, lineWidth: 0.75)
                    )
                    .onSubmit(submitNewTask)

                Button(action: submitNewTask) {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                            .font(.system(size: 10.5, weight: .bold))
                        Text(L("Add"))
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundColor(.black)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(
                        draftTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            ? Color.claudeOrange.opacity(0.45)
                            : Color.claudeOrange,
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                    )
                }
                .buttonStyle(.plain)
                .disabled(draftTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            HStack(spacing: 6) {
                Image(systemName: "timer")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(.white.opacity(0.55))
                Text(L("Check in after"))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(.white.opacity(0.7))

                Spacer(minLength: 4)

                HStack(spacing: 4) {
                    ForEach(Preferences.reminderDefaultChoices, id: \.self) { mins in
                        let selected = taskMinutes == mins
                        Button {
                            taskMinutes = mins
                        } label: {
                            Text(shortMinutes(mins))
                                .font(.system(size: 9.5, weight: selected ? .semibold : .medium, design: .rounded))
                                .foregroundColor(selected ? .black : .white.opacity(0.78))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(selected ? Color.memoryAmber : Color.white.opacity(0.08),
                                            in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    minuteStepper(value: $taskMinutes)

                    Button {
                        isRecurring.toggle()
                    } label: {
                        Image(systemName: "repeat")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(isRecurring ? .black : .white.opacity(0.72))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3.5)
                            .background(isRecurring ? Color.antigravityMint : Color.white.opacity(0.08),
                                        in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(L("Repeat automatically"))
                }
            }
        }
        .padding(10)
        .background(Color.obsidianInset, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.obsidianBorder, lineWidth: 0.75)
        )
    }

    // MARK: Tarefas pendentes

    private var tasksCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(L("Active tasks"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white.opacity(0.82))
                Spacer()
                if let active = store.activePrompt {
                    Text(L("Waiting reply: %@", active.title))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.memoryAmber)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }

            if store.pendingReminders.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "clock.badge.questionmark")
                        .font(.system(size: 13))
                        .foregroundColor(.white.opacity(0.4))
                    Text(L("Add a task and the mascot will ask if you finished after %d min.", defaultMinutes))
                        .font(.system(size: 10.5))
                        .foregroundColor(.white.opacity(0.55))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 8)
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(store.pendingReminders) { reminder in
                            pendingRow(reminder)
                        }
                    }
                }
                .frame(maxHeight: 196)
            }
        }
        .padding(10)
        .background(Color.obsidianInset, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.obsidianBorder, lineWidth: 0.75)
        )
    }

    private func pendingRow(_ reminder: MascotReminder) -> some View {
        let isAsking = store.activePrompt?.id == reminder.id
        return HStack(spacing: 8) {
            Button {
                store.markCompleted(reminder.id)
            } label: {
                Image(systemName: "circle")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.antigravityMint)
            }
            .buttonStyle(.plain)
            .help(L("Finished!"))

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(reminder.title)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if reminder.isRecurring {
                        Image(systemName: "repeat")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.antigravityMint)
                        if reminder.completedCount > 0 {
                            Text("×\(reminder.completedCount)")
                                .font(.system(size: 9, weight: .semibold, design: .rounded))
                                .foregroundColor(.antigravityMint.opacity(0.85))
                        }
                    }
                }

                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(pendingMetaText(for: reminder, now: context.date, isAsking: isAsking))
                        .font(.system(size: 9.5, design: .rounded).monospacedDigit())
                        .foregroundColor(isAsking ? .memoryAmber : .white.opacity(0.52))
                }
            }

            Spacer(minLength: 4)

            Button {
                store.triggerCheckInNow(reminder.id)
            } label: {
                Image(systemName: "bell.and.waves.left.and.right")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(.memoryAmber)
                    .frame(width: 22, height: 22)
                    .background(Color.memoryAmber.opacity(0.14), in: Circle())
            }
            .buttonStyle(.plain)
            .help(L("Ask now"))

            Button {
                store.delete(reminder.id)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(.white.opacity(0.48))
                    .frame(width: 22, height: 22)
                    .background(Color.white.opacity(0.06), in: Circle())
            }
            .buttonStyle(.plain)
            .help(L("Remove"))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            isAsking ? Color.memoryAmber.opacity(0.10) : Color.black.opacity(0.32),
            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(isAsking ? Color.memoryAmber.opacity(0.55) : Color.obsidianBorder, lineWidth: 0.75)
        )
    }

    private func pendingMetaText(for reminder: MascotReminder, now: Date, isAsking: Bool) -> String {
        let elapsed = max(0, Int(now.timeIntervalSince(reminder.createdAt)))
        let elapsedLabel = formatDurationBrief(elapsed)
        if isAsking {
            return L("Started %@ ago · mascot asking now", elapsedLabel)
        }
        let remaining = max(0, Int(ceil(reminder.nextCheckAt.timeIntervalSince(now))))
        return L("Started %@ ago · asks in %@", elapsedLabel, formatCountdown(remaining))
    }

    // MARK: Concluídas recentemente

    private var completedCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(L("Completed"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(.white.opacity(0.65))
                Spacer()
                Button(L("Clear completed")) {
                    store.clearCompleted()
                }
                .buttonStyle(.plain)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(.white.opacity(0.52))
            }

            ScrollView {
                VStack(spacing: 4) {
                    ForEach(store.completedReminders.prefix(6)) { reminder in
                        HStack(spacing: 7) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 11.5))
                                .foregroundColor(.antigravityMint)
                            Text(reminder.title)
                                .font(.system(size: 10.5))
                                .strikethrough()
                                .foregroundColor(.white.opacity(0.55))
                                .lineLimit(1)
                            Spacer()
                            Button {
                                store.reopen(reminder.id)
                            } label: {
                                Image(systemName: "arrow.uturn.backward")
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundColor(.white.opacity(0.55))
                            }
                            .buttonStyle(.plain)
                            .help(L("Restart timer"))

                            Button {
                                store.delete(reminder.id)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundColor(.white.opacity(0.45))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.black.opacity(0.24), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                }
            }
            .frame(maxHeight: 88)
        }
        .padding(10)
        .background(Color.obsidianInset, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.obsidianBorder, lineWidth: 0.75)
        )
    }

    // MARK: Parâmetros configuráveis

    private var parametersCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(.white.opacity(0.6))
                Text(L("Default check-in"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.84))
                Spacer(minLength: 4)
                HStack(spacing: 4) {
                    ForEach([5, 15, 30, 60, 120], id: \.self) { mins in
                        let selected = defaultMinutes == mins
                        Button {
                            updateDefaultMinutes(mins)
                        } label: {
                            Text(shortMinutes(mins))
                                .font(.system(size: 9.5, weight: selected ? .semibold : .medium, design: .rounded))
                                .foregroundColor(selected ? .black : .white.opacity(0.75))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(selected ? Color.claudeOrange : Color.white.opacity(0.08),
                                            in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    minuteStepper(value: Binding(
                        get: { defaultMinutes },
                        set: { updateDefaultMinutes($0) }
                    ))
                }
            }

            HStack(spacing: 6) {
                Image(systemName: "gobackward")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(.white.opacity(0.6))
                Text(L("Ask again after"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.84))
                Spacer(minLength: 4)
                HStack(spacing: 4) {
                    ForEach(Preferences.reminderSnoozeChoices, id: \.self) { mins in
                        let selected = snoozeMinutes == mins
                        Button {
                            snoozeMinutes = mins
                            Preferences.reminderSnoozeMinutes = mins
                        } label: {
                            Text(shortMinutes(mins))
                                .font(.system(size: 9.5, weight: selected ? .semibold : .medium, design: .rounded))
                                .foregroundColor(selected ? .black : .white.opacity(0.75))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(selected ? Color.antigravityMint : Color.white.opacity(0.08),
                                            in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack(spacing: 8) {
                Image(systemName: notifySystem ? "app.badge.fill" : "app.badge")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(notifySystem ? .antigravityMint : .white.opacity(0.55))
                Text(L("macOS notification"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.84))
                Spacer()
                Button {
                    notifySystem.toggle()
                    Preferences.reminderNotifySystem = notifySystem
                } label: {
                    Text(notifySystem ? L("On") : L("Off"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(notifySystem ? .black : .white.opacity(0.78))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(notifySystem ? Color.antigravityMint : Color.white.opacity(0.1),
                                    in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(10)
        .background(Color.obsidianInset, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.obsidianBorder, lineWidth: 0.75)
        )
    }

    private func minuteStepper(value: Binding<Int>) -> some View {
        HStack(spacing: 2) {
            Button {
                value.wrappedValue = max(1, value.wrappedValue - 5)
            } label: {
                Text("−")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.white.opacity(0.78))
                    .frame(width: 16, height: 18)
            }
            .buttonStyle(.plain)

            Text("\(value.wrappedValue)m")
                .font(.system(size: 9.5, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundColor(.white.opacity(0.92))
                .frame(minWidth: 26)

            Button {
                value.wrappedValue = min(480, value.wrappedValue + 5)
            } label: {
                Text("+")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.white.opacity(0.78))
                    .frame(width: 16, height: 18)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 3)
        .background(Color.black.opacity(0.35), in: Capsule())
        .overlay(Capsule().stroke(Color.obsidianBorder, lineWidth: 0.75))
    }

    private func updateDefaultMinutes(_ mins: Int) {
        let clamped = max(1, min(480, mins))
        defaultMinutes = clamped
        taskMinutes = clamped
        Preferences.reminderDefaultMinutes = clamped
    }

    private func submitNewTask() {
        let trimmed = draftTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        store.add(title: trimmed, intervalMinutes: taskMinutes, isRecurring: isRecurring)
        draftTitle = ""
    }

    private func shortMinutes(_ mins: Int) -> String {
        if mins >= 60 && mins % 60 == 0 {
            return "\(mins / 60)h"
        }
        return "\(mins)m"
    }

    private func formatDurationBrief(_ seconds: Int) -> String {
        if seconds < 60 { return "\(seconds)s" }
        let mins = seconds / 60
        if mins < 60 { return "\(mins)m" }
        return "\(mins / 60)h \(mins % 60)m"
    }

    private func formatCountdown(_ seconds: Int) -> String {
        let mins = seconds / 60
        let secs = seconds % 60
        if mins >= 60 {
            return "\(mins / 60)h \(mins % 60)m"
        }
        if mins > 0 {
            return String(format: "%d:%02d", mins, secs)
        }
        return "\(secs)s"
    }
}
