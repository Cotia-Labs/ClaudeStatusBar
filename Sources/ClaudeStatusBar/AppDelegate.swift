import AppKit
import Combine
import ServiceManagement
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var statusItem: NSStatusItem!
    private var gauge: MenuBarGauge!
    private var popover: NSPopover!
    private let store = UsageStore()
    private let memory = MemoryMonitor()
    private let activityMonitor = ClaudeActivityMonitor()
    private let reminderStore = MascotReminderStore()
    private let pomodoro = PomodoroManager()
    private let musicMonitor = MusicPlaybackMonitor()
    private let distractionGuard = PomodoroDistractionGuard()
    private let progressStore = MascotProgressStore()
    private var notch: NotchOverlay!
    private var sideDock: SideDockOverlay!
    private var desktopPet: DesktopPetOverlay!
    private var customizer: MascotCustomizerController!
    private var remindersController: MascotRemindersController!
    private var quickReminderBar: QuickReminderBarController!
    private var hotKeyManager: GlobalHotKeyManager!
    private var lastPopoverClose = Date.distantPast
    private var popoverDetailedActive = false
    private var cancellables: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        gauge = MenuBarGauge()
        gauge.onFrame = { [weak self] image in
            self?.statusItem.button?.image = image
            self?.statusItem.length = image.size.width
        }

        if let button = statusItem.button {
            button.imagePosition = .imageOnly
            button.target = self
            button.action = #selector(handleClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        popover = NSPopover()
        popover.behavior = .transient
        popover.appearance = NSAppearance(named: .darkAqua)
        popover.delegate = self

        notch = NotchOverlay(store: store,
                             memory: memory,
                             onClick: { [weak self] view in self?.togglePopover(anchoredTo: view, preferredEdge: .minY) },
                             onMenu: { [weak self] view in self?.showMenu(anchoredTo: view) })
        notch.onVisibilityChange = { [weak self] _ in self?.syncStatusItemVisibility() }
        notch.canExpand = { [weak self] in self?.popover.isShown != true }

        sideDock = SideDockOverlay(store: store,
                                   memory: memory,
                                   onClick: { [weak self] view in
                                       let edge = self?.sideDock.currentEdge.preferredPopoverEdge ?? .minX
                                       self?.togglePopover(anchoredTo: view, preferredEdge: edge)
                                   },
                                   onMenu: { [weak self] view in self?.showMenu(anchoredTo: view) })
        sideDock.onVisibilityChange = { [weak self] _ in self?.syncStatusItemVisibility() }
        sideDock.onAnchorMoved = { [weak self] anchor in self?.desktopPet.handleDockAnchorChanged(anchor) }
        sideDock.canExpand = { [weak self] in self?.popover.isShown != true }

        reminderStore.onSendSystemNotification = { [weak self] title, body in
            self?.store.sendNotification(title: title, body: body)
        }
        reminderStore.onReminderCompleted = { [weak self] in
            self?.progressStore.recordReminderCompleted()
            self?.desktopPet.playCelebrationBurst()
        }
        remindersController = MascotRemindersController(store: reminderStore)
        quickReminderBar = QuickReminderBarController(store: reminderStore)
        hotKeyManager = GlobalHotKeyManager { [weak self] action in
            guard let self else { return }
            switch action {
            case .quickReminder:
                self.quickReminderBar.toggle()
            case .pomodoroToggle:
                if self.pomodoro.isActive {
                    self.pomodoro.togglePause()
                } else {
                    self.pomodoro.startFocus()
                    self.setDesktopPetVisible(true)
                }
            case .toggleMascot:
                self.toggleDesktopPet()
            case .openStudio:
                self.openMascotCustomizer()
            }
        }

        pomodoro.onNotify = { [weak self] title, body in
            self?.store.sendNotification(title: title, body: body)
        }
        pomodoro.onPhaseCompleted = { [weak self] phase in
            if phase == .focus {
                self?.progressStore.recordPomodoroFocus()
            }
            self?.desktopPet.playCelebrationBurst()
        }

        activityMonitor.$activity
            .receive(on: RunLoop.main)
            .sink { [weak self] newActivity in
                if newActivity == .celebrating {
                    self?.progressStore.recordCodingSession()
                }
            }
            .store(in: &cancellables)

        distractionGuard.isFocusActive = { [weak self] in
            guard let self else { return false }
            return self.pomodoro.isActive && self.pomodoro.phase == .focus && !self.pomodoro.isPaused
        }
        distractionGuard.onDistraction = { [weak self] appName in
            self?.setDesktopPetVisible(true)
            self?.desktopPet.triggerDistractionWarning(appName: appName)
        }

        desktopPet = DesktopPetOverlay(
            monitor: activityMonitor,
            reminders: reminderStore,
            memory: memory,
            pomodoro: pomodoro,
            music: musicMonitor,
            dockAnchorProvider: { [weak self] in self?.sideDock.currentAnchor },
            onOpenCustomizer: { [weak self] in self?.openMascotCustomizer() },
            onOpenReminders: { [weak self] in self?.openMascotReminders() },
            onQuickReminder: { [weak self] in self?.quickReminderBar.show() },
            onToggleHooks: { [weak self] in _ = self?.toggleClaudeHooksAction() },
            onHidePet: { [weak self] in self?.setDesktopPetVisible(false) }
        )

        customizer = MascotCustomizerController(
            monitor: activityMonitor,
            pomodoro: pomodoro,
            progress: progressStore,
            onAppearanceChange: { [weak self] in self?.desktopPet.refreshAppearance() },
            onMovementStyleChange: { [weak self] in self?.desktopPet.refreshAppearance() },
            onParachuteTest: { [weak self] in self?.desktopPet.triggerParachuteDrop() },
            onHangTest: { [weak self] in self?.desktopPet.hangAtTop(countdownNow: true) },
            onSitTest: { [weak self] in self?.desktopPet.sitOnDock(animated: true) },
            onPerchWindowTest: { [weak self] in self?.desktopPet.sitOnActiveWindow(animated: true) },
            onAngryTest: { [weak self] in self?.desktopPet.triggerAngryReaction() },
            onShootTest: { [weak self] in self?.desktopPet.triggerShootingRampage() },
            onStayStillChange: { [weak self] in self?.desktopPet.syncStayStillPreference() },
            onHangDurationChange: { [weak self] duration in self?.desktopPet.updateHangDuration(duration) },
            onOpenReminders: { [weak self] in self?.openMascotReminders() },
            onPreviewPose: { [weak self] pose in self?.desktopPet.previewPose(pose) },
            onEnsurePetVisible: { [weak self] in self?.setDesktopPetVisible(true) },
            onHotKeysChanged: { [weak self] in self?.hotKeyManager.reload() },
            onSuspendHotKeys: { [weak self] suspended in self?.hotKeyManager.setSuspended(suspended) },
            onSettingsImported: { [weak self] in
                self?.reminderStore.reloadFromPreferences()
                self?.progressStore.reloadFromPreferences()
                self?.hotKeyManager.reload()
                self?.desktopPet.refreshAppearance()
                self?.desktopPet.syncStayStillPreference()
                self?.desktopPet.updateHangDuration(Preferences.desktopPetHangDuration)
            },
            onToggleHooks: { [weak self] in self?.toggleClaudeHooksAction() ?? ClaudeHooksInstaller.isInstalled }
        )

        syncMemoryMonitor()
        applyOverlays()
        desktopPet.apply()

        observeStore()
        store.start()
    }

    private func applyOverlays() {
        notch.apply()
        sideDock.apply()
        syncStatusItemVisibility()
    }

    private func syncStatusItemVisibility() {
        statusItem.isVisible = !notch.isShowing && !sideDock.isShowing
    }

    private func syncMemoryMonitor() {
        if Preferences.showMemoryInNotch {
            memory.start()
        } else {
            memory.stop()
        }
    }

    private func observeStore() {
        store.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.renderGauge() }
            .store(in: &cancellables)
        renderGauge()
    }

    private func renderGauge() {
        gauge.update(fraction: store.sessionFraction,
                     level: store.level,
                     stale: store.usageError != nil)
        statusItem.button?.toolTip = tooltip
    }

    private var tooltip: String {
        if let error = store.usageError { return error }
        guard let window = store.usage?.session else { return L("Checking Claude usage…") }
        let percent = L("Current session: %d%% used", Int(window.utilization.rounded()))
        guard let resetsAt = window.resetsAt else { return percent }
        return L("%1$@ · resets in %2$@", percent, Formatters.countdown(to: resetsAt))
    }

    // MARK: - Interaction

    @objc private func handleClick(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        let isSecondary = event?.type == .rightMouseUp
            || event?.modifierFlags.contains(.control) == true
        if isSecondary {
            showMenu(anchoredTo: sender)
        } else {
            togglePopover(anchoredTo: sender)
        }
    }

    private func makePopoverController() -> NSHostingController<UsagePanel> {
        let controller = NSHostingController(
            rootView: UsagePanel(store: store,
                                 memory: memory,
                                 onRefresh: { [weak self] in self?.store.refresh(force: true) },
                                 onOpenMenu: { [weak self] view in self?.showMenu(anchoredTo: view) },
                                 onUpdate: { [weak self] in self?.store.actOnUpdate() })
        )
        controller.sizingOptions = [.preferredContentSize]
        return controller
    }

    func popoverWillClose(_ notification: Notification) {
        lastPopoverClose = Date()
    }

    func popoverDidClose(_ notification: Notification) {
        if popoverDetailedActive {
            popoverDetailedActive = false
            memory.endDetailedView()
        }
        popover.contentViewController = nil
    }

    private func togglePopover(anchoredTo anchor: NSView, preferredEdge: NSRectEdge = .minY) {
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        // Em popovers `.transient`, o clique no painel não-ativável já fecha o
        // popover no `mouseDown`; evita reabri-lo imediatamente no `mouseUp`.
        if Date().timeIntervalSince(lastPopoverClose) < 0.25 {
            return
        }

        if Preferences.showMemoryInNotch && !popoverDetailedActive {
            popoverDetailedActive = true
            memory.beginDetailedView()
        }
        let controller = makePopoverController()
        popover.contentViewController = controller
        controller.view.layoutSubtreeIfNeeded()
        popover.contentSize = controller.view.fittingSize
        popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: preferredEdge)
        popover.contentViewController?.view.window?.makeKey()
        NSApp.activate(ignoringOtherApps: true)
        store.refresh()
    }

    private func showMenu(anchoredTo view: NSView) {
        let menu = NSMenu()

        let versionItem = NSMenuItem(title: "\(AppInfo.displayName) \(AppInfo.versionLabel)",
                                     action: nil,
                                     keyEquivalent: "")
        versionItem.isEnabled = false
        menu.addItem(versionItem)

        let publisherItem = NSMenuItem(title: AppInfo.signature,
                                       action: #selector(openPublisher),
                                       keyEquivalent: "")
        publisherItem.target = self
        menu.addItem(publisherItem)
        menu.addItem(.separator())

        menu.addItem(submenu(L("Update interval"),
                             options: Preferences.refreshChoices,
                             current: Preferences.refreshInterval,
                             title: describe(interval:),
                             action: #selector(setInterval(_:))))

        let availableModes = DisplayMode.allCases.filter { $0 != .notch || NotchOverlay.isAvailable }
        menu.addItem(submenu(L("Display mode"),
                             options: availableModes,
                             current: Preferences.displayMode,
                             title: \.title,
                             action: #selector(setDisplayMode(_:))))

        let screens = NSScreen.screens
        if Preferences.displayMode == .sideDock {
            menu.addItem(submenu(L("Dock position"),
                                 options: SideDockEdge.allCases,
                                 current: sideDock.currentEdge,
                                 title: \.title,
                                 action: #selector(setSideDockEdge(_:))))

            if screens.count > 1 {
                let nextItem = NSMenuItem(title: L("Move status to next screen"),
                                          action: #selector(moveSideDockToNextScreen),
                                          keyEquivalent: "")
                nextItem.target = self
                menu.addItem(nextItem)

                let currentScreen = sideDock.currentScreen ?? screens[0]
                menu.addItem(submenu(L("Status screen"),
                                     options: screens,
                                     current: currentScreen,
                                     title: \.localizedName,
                                     action: #selector(setSideDockScreen(_:))))
            }
        }

        menu.addItem(submenu(L("Menu bar"),
                             options: MenuBarStyle.allCases,
                             current: Preferences.menuBarStyle,
                             title: \.title,
                             action: #selector(setMenuBarStyle(_:))))

        menu.addItem(submenu(L("Discreet below"),
                             options: Preferences.discreetChoices,
                             current: Preferences.discreetBelowPercent,
                             title: describe(discreet:),
                             action: #selector(setDiscreet(_:))))

        menu.addItem(toggle(L("Show Mac memory"),
                            #selector(toggleNotchMemory),
                            on: Preferences.showMemoryInNotch))
        menu.addItem(toggle(L("Show Google Antigravity"),
                            #selector(toggleAntigravity),
                            on: Preferences.showAntigravity))
        menu.addItem(toggle(L("Desktop mascot"),
                            #selector(toggleDesktopPet),
                            on: Preferences.showDesktopPet))

        let customizerItem = NSMenuItem(title: L("Customize mascot…"),
                                        action: #selector(openMascotCustomizer),
                                        keyEquivalent: "")
        customizerItem.target = self
        menu.addItem(customizerItem)

        let pendingReminders = reminderStore.pendingCount
        let remindersTitle = pendingReminders > 0
            ? L("Mascot reminders (%d)…", pendingReminders)
            : L("Mascot reminders…")
        let remindersItem = NSMenuItem(title: remindersTitle,
                                       action: #selector(openMascotReminders),
                                       keyEquivalent: "")
        remindersItem.target = self
        menu.addItem(remindersItem)

        let quickReminderItem = NSMenuItem(title: L("Quick reminder… (⌥⌘R)"),
                                           action: #selector(openQuickReminder),
                                           keyEquivalent: "")
        quickReminderItem.target = self
        menu.addItem(quickReminderItem)

        let pomodoroTitle = pomodoro.isActive
            ? L("Focus mode (%@)", pomodoro.formattedRemaining)
            : L("Focus mode (Pomodoro)")
        let pomodoroItem = NSMenuItem(title: pomodoroTitle, action: nil, keyEquivalent: "")
        let pomodoroMenu = NSMenu()
        let focusStart = NSMenuItem(title: L("Start focus (%d min)", Preferences.pomodoroFocusMinutes),
                                    action: #selector(startPomodoroFocus),
                                    keyEquivalent: "")
        focusStart.target = self
        pomodoroMenu.addItem(focusStart)

        let breakStart = NSMenuItem(title: L("Start break (%d min)", Preferences.pomodoroBreakMinutes),
                                    action: #selector(startPomodoroBreak),
                                    keyEquivalent: "")
        breakStart.target = self
        pomodoroMenu.addItem(breakStart)

        if pomodoro.isActive {
            pomodoroMenu.addItem(.separator())
            let pauseItem = NSMenuItem(title: pomodoro.isPaused ? L("Resume") : L("Pause"),
                                       action: #selector(togglePomodoroPause),
                                       keyEquivalent: "")
            pauseItem.target = self
            pomodoroMenu.addItem(pauseItem)

            let stopItem = NSMenuItem(title: L("Stop"),
                                      action: #selector(stopPomodoro),
                                      keyEquivalent: "")
            stopItem.target = self
            pomodoroMenu.addItem(stopItem)
        }
        pomodoroItem.submenu = pomodoroMenu
        menu.addItem(pomodoroItem)

        let hooksTitle = ClaudeHooksInstaller.isInstalled
            ? L("Disconnect Claude Code hooks")
            : L("Connect Claude Code hooks")
        let hooksItem = NSMenuItem(title: hooksTitle,
                                   action: #selector(toggleClaudeHooks),
                                   keyEquivalent: "")
        hooksItem.target = self
        menu.addItem(hooksItem)

        menu.addItem(toggle(L("Warn at 80% and 95%"),
                            #selector(toggleNotify),
                            on: Preferences.notifyOnChange))
        menu.addItem(toggle(L("Check for updates automatically"),
                            #selector(toggleUpdateCheck),
                            on: Preferences.checkForUpdates))
        menu.addItem(toggle(L("Open at login"),
                            #selector(toggleLaunchAtLogin),
                            on: SMAppService.mainApp.status == .enabled))

        menu.addItem(.separator())
        let accountItem = AppLogin.shared.isSignedIn
            ? NSMenuItem(title: L("Sign out of Claude"), action: #selector(signOut(_:)), keyEquivalent: "")
            : NSMenuItem(title: L("Sign in with Claude…"), action: #selector(signIn(_:)), keyEquivalent: "")
        accountItem.target = self
        accountItem.representedObject = AppLogin.shared
        menu.addItem(accountItem)

        let secondItem = AppLogin.second.isSignedIn
            ? NSMenuItem(title: L("Remove second account"), action: #selector(signOut(_:)), keyEquivalent: "")
            : NSMenuItem(title: L("Add second account…"), action: #selector(signIn(_:)), keyEquivalent: "")
        secondItem.target = self
        secondItem.representedObject = AppLogin.second
        menu.addItem(secondItem)

        let updateItem = NSMenuItem(
            title: store.availableUpdate.map { L("Download version %@", $0.version) }
                ?? L("Check for updates…"),
            action: #selector(checkForUpdates),
            keyEquivalent: "")
        updateItem.target = self
        menu.addItem(updateItem)

        let statusItemEntry = NSMenuItem(title: L("Open status.anthropic.com"),
                                         action: #selector(openStatusPage),
                                         keyEquivalent: "")
        statusItemEntry.target = self
        menu.addItem(statusItemEntry)

        let licenseItem = NSMenuItem(title: L("License: noncommercial use"),
                                     action: #selector(openLicense),
                                     keyEquivalent: "")
        licenseItem.target = self
        menu.addItem(licenseItem)

        let quit = NSMenuItem(title: L("Quit"), action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(.separator())
        menu.addItem(quit)

        menu.popUp(positioning: nil,
                   at: NSPoint(x: 0, y: view.bounds.height + 4),
                   in: view)
    }

    /// One checkmarked submenu per setting; the chosen value rides along in
    /// `representedObject` so the action just reads it back.
    private func submenu<Value: Equatable>(_ title: String,
                                           options: [Value],
                                           current: Value,
                                           title itemTitle: (Value) -> String,
                                           action: Selector) -> NSMenuItem {
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let child = NSMenu()
        for option in options {
            let item = NSMenuItem(title: itemTitle(option), action: action, keyEquivalent: "")
            item.target = self
            item.representedObject = option
            item.state = option == current ? .on : .off
            child.addItem(item)
        }
        parent.submenu = child
        return parent
    }

    private func toggle(_ title: String, _ selector: Selector, on: Bool) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: "")
        item.target = self
        item.state = on ? .on : .off
        return item
    }

    private func describe(interval: TimeInterval) -> String {
        if interval < 60 { return L("%d seconds", Int(interval)) }
        let minutes = Int(interval / 60)
        return minutes == 1 ? L("1 minute") : L("%d minutes", minutes)
    }

    private func describe(discreet percent: Int) -> String {
        percent == 0 ? L("Off") : "\(percent)%"
    }

    // MARK: - Actions

    @objc private func setInterval(_ sender: NSMenuItem) {
        guard let interval = sender.representedObject as? TimeInterval else { return }
        Preferences.refreshInterval = interval
        store.rescheduleTimer()
    }

    @objc private func setMenuBarStyle(_ sender: NSMenuItem) {
        guard let style = sender.representedObject as? MenuBarStyle else { return }
        Preferences.menuBarStyle = style
        renderGauge()
    }

    @objc private func setDiscreet(_ sender: NSMenuItem) {
        guard let percent = sender.representedObject as? Int else { return }
        Preferences.discreetBelowPercent = percent
        renderGauge()
    }

    @objc private func toggleUpdateCheck() {
        Preferences.checkForUpdates.toggle()
        store.applyUpdatePreference()
    }

    /// Se já sabemos de uma versão nova, o item vira o atalho de download.
    @objc private func checkForUpdates() {
        store.actOnUpdate()
    }

    @objc private func setDisplayMode(_ sender: NSMenuItem) {
        guard let mode = sender.representedObject as? DisplayMode else { return }
        Preferences.displayMode = mode
        applyOverlays()
    }

    @objc private func setSideDockEdge(_ sender: NSMenuItem) {
        guard let edge = sender.representedObject as? SideDockEdge else { return }
        sideDock.moveToEdge(edge)
    }

    @objc private func moveSideDockToNextScreen() {
        sideDock.moveToNextScreen()
    }

    @objc private func setSideDockScreen(_ sender: NSMenuItem) {
        guard let screen = sender.representedObject as? NSScreen else { return }
        sideDock.moveToScreen(screen)
    }

    @objc private func toggleNotchMemory() {
        Preferences.showMemoryInNotch.toggle()
        syncMemoryMonitor()
        applyOverlays()
    }

    @objc private func toggleAntigravity() {
        Preferences.showAntigravity.toggle()
        applyOverlays()
        store.antigravityPreferenceChanged()
    }

    @objc private func toggleDesktopPet() {
        setDesktopPetVisible(!Preferences.showDesktopPet)
    }

    @objc private func openQuickReminder() {
        quickReminderBar.show()
    }

    @objc private func startPomodoroFocus() {
        pomodoro.startFocus()
        setDesktopPetVisible(true)
    }

    @objc private func startPomodoroBreak() {
        pomodoro.startBreak()
        setDesktopPetVisible(true)
    }

    @objc private func togglePomodoroPause() {
        pomodoro.togglePause()
    }

    @objc private func stopPomodoro() {
        pomodoro.stop()
    }

    private func setDesktopPetVisible(_ visible: Bool) {
        Preferences.showDesktopPet = visible
        desktopPet.apply()
    }

    @objc private func openMascotCustomizer() {
        customizer.show()
    }

    @objc private func openMascotReminders() {
        remindersController.show()
    }

    @objc private func toggleClaudeHooks() {
        _ = toggleClaudeHooksAction()
    }

    @discardableResult
    private func toggleClaudeHooksAction() -> Bool {
        do {
            if ClaudeHooksInstaller.isInstalled {
                try ClaudeHooksInstaller.uninstall()
            } else {
                try ClaudeHooksInstaller.install()
                if !Preferences.showDesktopPet {
                    setDesktopPetVisible(true)
                }
            }
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = L("Could not update Claude Code hooks")
            alert.runModal()
        }
        return ClaudeHooksInstaller.isInstalled
    }

    @objc private func toggleNotify() {
        Preferences.notifyOnChange.toggle()
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = L("Could not change the open-at-login setting")
            alert.runModal()
        }
    }

    /// Abre o login no navegador e pede o código que a página de retorno mostra.
    /// Na segunda conta, entre com outro usuário no navegador (ou numa janela anônima).
    @objc private func signIn(_ sender: NSMenuItem) {
        guard let login = sender.representedObject as? AppLogin else { return }
        Task { @MainActor in
            NSWorkspace.shared.open(await login.beginLogin())

            let alert = NSAlert()
            alert.messageText = L("Sign in with Claude")
            alert.informativeText = L("Finish signing in in the browser, then paste the code shown on the page.")
            if login === AppLogin.second {
                alert.informativeText += "\n\n" + L("Use the other account: if the browser is already signed in to the first one, sign out there or paste the link in a private window.")
            }
            let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
            field.placeholderString = L("Paste the code here")
            alert.accessoryView = field
            alert.addButton(withTitle: L("Sign in"))
            alert.addButton(withTitle: L("Cancel"))
            alert.window.initialFirstResponder = field
            alert.window.level = .floating
            NSApp.activate(ignoringOtherApps: true)
            guard alert.runModal() == .alertFirstButtonReturn else { return }

            do {
                try await login.finishLogin(code: field.stringValue)
                store.credentialsChanged()
            } catch {
                let failure = NSAlert(error: error)
                failure.messageText = L("Could not sign in")
                failure.runModal()
            }
        }
    }

    @objc private func signOut(_ sender: NSMenuItem) {
        guard let login = sender.representedObject as? AppLogin else { return }
        Task { @MainActor in
            await login.signOut()
            store.credentialsChanged()
        }
    }

    @objc private func openPublisher() {
        NSWorkspace.shared.open(AppInfo.publisherURL)
    }

    @objc private func openLicense() {
        NSWorkspace.shared.open(
            URL(string: "https://github.com/Cotia-Labs/ClaudeStatusBar/blob/main/LICENSE.md")!
        )
    }

    @objc private func openStatusPage() {
        NSWorkspace.shared.open(URL(string: "https://status.anthropic.com")!)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
