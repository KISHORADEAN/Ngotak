import AppKit
import ApplicationServices

final class AppDelegate: NSObject, NSApplicationDelegate {

    private let store = ConfigStore.shared
    // One shared instance so saved frames, animations and stash state are consistent.
    private let windowManager = WindowManager.shared
    private let layoutStore = LayoutStore.shared
    private var dragSnap: DragSnapManager?
    private var statusItem: NSStatusItem?
    private var settingsController: SettingsWindowController?
    private var todoController: TodoWindowController?
    private let suggestionPanel = IntelligenceSuggestionPanel()
    private var lastAutoSuggestionAt: Date?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        // Hung or unresponsive target apps used to block every AX call for the
        // system default (~6s), freezing drags and layout restores.
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.75)

        // One agent only: two copies would fight over the same Carbon hotkeys
        // and the same LaunchAgent label. Second launch just surfaces the first.
        let bundleID = Bundle.main.bundleIdentifier ?? "com.ngotak.app"
        if let other = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .first(where: { $0.processIdentifier != getpid() }) {
            other.activate()
            NSApp.terminate(nil)
            return
        }

        LaunchAtLogin.reconcile(enabled: store.config.launchAtLogin)

        dragSnap = DragSnapManager(windowManager: windowManager)
        dragSnap?.start()

        HotKeyManager.shared.onAction = { [weak self] action in
            self?.windowManager.perform(action)
        }
        registerHotKeys()

        MouseTriggerManager.shared.onAction = { [weak self] action in
            self?.windowManager.perform(action)
        }
        MouseTriggerManager.shared.onModifierOnlyTrigger = { _ in }
        MouseTriggerManager.shared.start()
        AppRuleManager.shared.start()

        store.onChange = { [weak self] in
            self?.registerHotKeys()
            self?.applyStatusItem()
            MouseTriggerManager.shared.restart()
            self?.syncIntelligenceMonitoring()
        }

        ApplicationContextMonitor.shared.onChange = { [weak self] context in
            self?.handleIntelligenceContext(context)
        }
        NotificationCenter.default.addObserver(
            forName: .ngotakRequestIntelligenceSuggestion,
            object: nil, queue: .main) { [weak self] _ in
            self?.presentIntelligenceSuggestion(ignoreCooldown: true)
        }
        syncIntelligenceMonitoring()

        layoutStore.onChange = { [weak self] in
            self?.rebuildMenu()
        }

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil,
                                               queue: .main) { [weak self] _ in
            guard let self else { return }
            LayoutStore.shared.restoreLayouts(
                forConnectedDisplays: self.windowManager.connectedDisplayIdentifiers())
        }

        setupStatusItem()

        // A menu-bar-only app with no window looks like it failed to launch.
        // Show Settings on every manual launch; the login item passes
        // --background so it starts quietly.
        let launchedInBackground = CommandLine.arguments.contains("--background")
        if !launchedInBackground {
            _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                self?.openSettings()
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettings()
        return true
    }

    // MARK: Accessibility

    /// Tracks the last observed trust state so a revocation is reported once,
    /// instead of every AX call silently doing nothing.
    private var accessibilityWasTrusted = AXIsProcessTrusted()

    func applicationDidBecomeActive(_ notification: Notification) {
        let trusted = AXIsProcessTrusted()
        if accessibilityWasTrusted && !trusted {
            presentAccessibilityAlert(revoked: true)
        } else if !accessibilityWasTrusted && trusted {
            // Observers skipped while untrusted can attach now.
            AppRuleManager.shared.start()
        }
        accessibilityWasTrusted = trusted
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Carbon hotkeys, event taps and AX observers outlive the process only
        // as garbage; release them explicitly so a relaunch starts clean.
        dragSnap?.stop()
        MouseTriggerManager.shared.stop()
        AppRuleManager.shared.stop()
        ApplicationContextMonitor.shared.stop()
        HotKeyManager.shared.unregisterAll()
    }

    private func presentAccessibilityAlert(revoked: Bool) {
        let alert = NSAlert()
        alert.messageText = revoked
            ? "Accessibility permission was turned off"
            : "Accessibility permission required"
        alert.informativeText = """
        Ngotak needs Accessibility access to move and resize windows. Open \
        System Settings → Privacy & Security → Accessibility, enable Ngotak, \
        then relaunch Ngotak.
        """
        alert.addButton(withTitle: "Open Settings")
        alert.addButton(withTitle: "Later")
        if alert.runModal() == .alertFirstButtonReturn {
            openAccessibilitySettings()
        }
    }

    private func openAccessibilitySettings() {
        guard let url = URL(string:
            "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
        NSWorkspace.shared.open(url)
    }

    // MARK: Intelligence

    /// Event-driven only: starts/stops the NSWorkspace observers to match the
    /// user's settings. No timers or polling.
    private func syncIntelligenceMonitoring() {
        let intelligence = store.config.intelligence
        if intelligence.enabled && intelligence.contextDetectionEnabled {
            ApplicationContextMonitor.shared.start()
        } else {
            ApplicationContextMonitor.shared.stop()
        }
    }

    private func handleIntelligenceContext(_ context: ApplicationContext) {
        let settings = store.config.intelligence
        guard settings.enabled, settings.automaticSuggestions else { return }
        // At most one automatic card a minute even when several rules un-cooldown.
        if let last = lastAutoSuggestionAt, Date().timeIntervalSince(last) < 60 { return }
        presentIntelligenceSuggestion(ignoreCooldown: false, context: context)
    }

    private func presentIntelligenceSuggestion(ignoreCooldown: Bool,
                                               context: ApplicationContext? = nil) {
        let settings = store.config.intelligence
        guard settings.enabled else { return }
        let snapshot = context
            ?? (ApplicationContextMonitor.shared.isRunning
                ? ApplicationContextMonitor.shared.context
                : ApplicationContext.live())
        guard let suggestion = IntelligenceEngine.shared.topSuggestion(
            context: snapshot, settings: settings, ignoringCooldown: ignoreCooldown) else {
            if ignoreCooldown { NSSound.beep() }
            return
        }
        lastAutoSuggestionAt = Date()
        IntelligenceEngine.shared.recordShown(suggestion)
        suggestionPanel.show(suggestion) { applied in
            // Applying is the only path that moves windows; only a click gets here.
            _ = WorkspaceManager.shared.apply(applied)
            IntelligenceEngine.shared.markAccepted(ruleID: applied.ruleID)
        }
    }

    // MARK: Hotkeys

    private func registerHotKeys() {
        let shortcuts = WindowAction.allCases.compactMap { action -> (WindowAction, Shortcut)? in
            guard let shortcut = store.shortcut(for: action) else { return nil }
            return (action, shortcut)
        }
        HotKeyManager.shared.register(shortcuts: shortcuts)
    }

    // MARK: Menu bar

    private func setupStatusItem() {
        applyStatusItem()
    }

    /// Creates/updates or removes the menu bar icon to match the config.
    private func applyStatusItem() {
        let config = store.config
        if config.hideMenuBarIcon {
            if let item = statusItem {
                NSStatusBar.system.removeStatusItem(item)
                statusItem = nil
            }
            return
        }
        if statusItem == nil {
            statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        }
        if let button = statusItem?.button {
            let size = CGFloat(min(max(config.menuBarIconSize, 10), 28))
            let symbolConfig = NSImage.SymbolConfiguration(pointSize: size, weight: .regular)
            button.image = NSImage(systemSymbolName: "rectangle.split.2x1",
                                   accessibilityDescription: "Ngotak")?
                .withSymbolConfiguration(symbolConfig)
            button.image?.isTemplate = config.menuBarIconStyle == .template
            button.contentTintColor = config.menuBarIconStyle == .accent ? .controlAccentColor : nil
            button.toolTip = "Ngotak — window snapping"
        }
        rebuildMenu()
    }

    private func rebuildMenu() {
        let menu = NSMenu()

        if !AXIsProcessTrusted() {
            let warning = NSMenuItem(title: "Accessibility Permission Required…",
                                     action: #selector(checkAccessibility),
                                     keyEquivalent: "")
            warning.target = self
            warning.image = NSImage(systemSymbolName: "exclamationmark.triangle",
                                    accessibilityDescription: nil)
            menu.addItem(warning)
            menu.addItem(.separator())
        }

        let quickActions: [WindowAction] = [.leftHalf, .rightHalf, .topHalf, .bottomHalf,
                                            .topLeft, .topRight, .bottomLeft, .bottomRight,
                                            .maximize, .center]
        for action in quickActions {
            menu.addItem(menuItem(for: action))
        }
        menu.addItem(.separator())

        let allItem = NSMenuItem(title: "All Actions", action: nil, keyEquivalent: "")
        let allMenu = NSMenu()
        for category in ActionCategory.allCases {
            let categoryItem = NSMenuItem(title: category.rawValue, action: nil, keyEquivalent: "")
            let categoryMenu = NSMenu()
            for action in category.actions {
                categoryMenu.addItem(menuItem(for: action))
            }
            categoryItem.submenu = categoryMenu
            allMenu.addItem(categoryItem)
        }
        allItem.submenu = allMenu
        menu.addItem(allItem)

        let stashItem = NSMenuItem(title: "Stash", action: nil, keyEquivalent: "")
        let stashMenu = NSMenu()
        for action in [WindowAction.stashLeft, .stashRight, .stashTop, .stashBottom] {
            stashMenu.addItem(menuItem(for: action))
        }
        stashMenu.addItem(.separator())

        let tabsItem = NSMenuItem(title: "Stash Tabs", action: nil, keyEquivalent: "")
        let tabsMenu = NSMenu()
        let tabPairs: [(WindowAction, WindowAction)] = [
            (.stashLeftTab1, .unstashLeftTab1), (.stashLeftTab2, .unstashLeftTab2), (.stashLeftTab3, .unstashLeftTab3),
            (.stashRightTab1, .unstashRightTab1), (.stashRightTab2, .unstashRightTab2), (.stashRightTab3, .unstashRightTab3),
            (.stashTopTab1, .unstashTopTab1), (.stashTopTab2, .unstashTopTab2), (.stashTopTab3, .unstashTopTab3),
            (.stashBottomTab1, .unstashBottomTab1), (.stashBottomTab2, .unstashBottomTab2), (.stashBottomTab3, .unstashBottomTab3)
        ]
        for (stashAction, unstashAction) in tabPairs {
            tabsMenu.addItem(menuItem(for: stashAction))
            tabsMenu.addItem(menuItem(for: unstashAction))
        }
        tabsItem.submenu = tabsMenu
        stashMenu.addItem(tabsItem)

        stashMenu.addItem(.separator())
        stashMenu.addItem(menuItem(for: .unstashAll))
        stashItem.submenu = stashMenu
        menu.addItem(stashItem)

        let windowItem = NSMenuItem(title: "Window", action: nil, keyEquivalent: "")
        let windowMenu = NSMenu()
        for action in [WindowAction.minimize, .minimizeOthers, .hideApp,
                       .unminimizeAll, .cascade, .pinWindow, .toggleFullScreen,
                       .chainNext] {
            windowMenu.addItem(menuItem(for: action))
        }
        windowItem.submenu = windowMenu
        menu.addItem(windowItem)

        menu.addItem(makeLayoutsMenuItem())

        let todoItem = NSMenuItem(title: "Todo List",
                                  action: #selector(openTodo),
                                  keyEquivalent: "")
        todoItem.target = self
        menu.addItem(todoItem)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "Settings…",
                                      action: #selector(openSettings),
                                      keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let aboutItem = NSMenuItem(title: "About Ngotak",
                                   action: #selector(showAbout),
                                   keyEquivalent: "")
        aboutItem.target = self
        menu.addItem(aboutItem)

        let relaunchItem = NSMenuItem(title: "Relaunch Ngotak",
                                      action: #selector(relaunch),
                                      keyEquivalent: "")
        relaunchItem.target = self
        menu.addItem(relaunchItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit Ngotak",
                                  action: #selector(NSApplication.terminate(_:)),
                                  keyEquivalent: "q")
        quitItem.target = NSApp
        menu.addItem(quitItem)

        statusItem?.menu = menu
    }

    private func menuItem(for action: WindowAction) -> NSMenuItem {
        var title = action.title
        if let shortcut = store.shortcut(for: action) {
            title += "    \(shortcut.displayString)"
        }
        let item = NSMenuItem(title: title,
                              action: #selector(performMenuAction(_:)),
                              keyEquivalent: "")
        item.target = self
        item.representedObject = action.rawValue
        return item
    }

    private func makeLayoutsMenuItem() -> NSMenuItem {
        let root = NSMenuItem(title: "Layouts", action: nil, keyEquivalent: "")
        let submenu = NSMenu()

        let save = NSMenuItem(title: "Save Current Layout…",
                              action: #selector(saveLayout),
                              keyEquivalent: "")
        save.target = self
        submenu.addItem(save)

        let autoSave = NSMenuItem(title: "Save as Auto-Restore Layout…",
                                  action: #selector(saveAutoLayout),
                                  keyEquivalent: "")
        autoSave.target = self
        submenu.addItem(autoSave)

        if !layoutStore.layouts.isEmpty {
            submenu.addItem(.separator())
            for layout in layoutStore.layouts {
                let item = NSMenuItem(title: "Apply “\(layout.name)” (\(layout.windows.count) windows)",
                                      action: #selector(applyLayout(_:)),
                                      keyEquivalent: "")
                item.target = self
                item.representedObject = layout.id.uuidString
                submenu.addItem(item)
            }
            submenu.addItem(.separator())
            let deleteItem = NSMenuItem(title: "Delete Layout", action: nil, keyEquivalent: "")
            let deleteMenu = NSMenu()
            for layout in layoutStore.layouts {
                let item = NSMenuItem(title: layout.name,
                                      action: #selector(deleteLayout(_:)),
                                      keyEquivalent: "")
                item.target = self
                item.representedObject = layout.id.uuidString
                deleteMenu.addItem(item)
            }
            deleteItem.submenu = deleteMenu
            submenu.addItem(deleteItem)
        }

        root.submenu = submenu
        return root
    }

    private func promptForLayoutName(title: String, defaultName: String) -> String? {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = "The current window arrangement will be saved."
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        let field = NSTextField(string: defaultName)
        field.frame = NSRect(x: 0, y: 0, width: 260, height: 24)
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        let name = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? defaultName : name
    }

    @objc private func saveLayout() {
        guard let name = promptForLayoutName(title: "Save Layout",
                                             defaultName: "Layout \(layoutStore.layouts.count + 1)") else {
            return
        }
        layoutStore.saveLayout(named: name)
    }

    @objc private func saveAutoLayout() {
        guard let name = promptForLayoutName(title: "Save Auto-Restore Layout",
                                             defaultName: "Auto \(layoutStore.layouts.count + 1)") else {
            return
        }
        layoutStore.saveLayout(named: "[Auto] " + name)
    }

    @objc private func applyLayout(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let layout = layoutStore.layouts.first(where: { $0.id.uuidString == raw }) else { return }
        layoutStore.apply(layout)
    }

    @objc private func deleteLayout(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let layout = layoutStore.layouts.first(where: { $0.id.uuidString == raw }) else { return }
        layoutStore.delete(layout)
    }

    @objc private func openTodo() {
        if todoController == nil {
            todoController = TodoWindowController()
        }
        todoController?.showWindow(nil)
    }

    @objc private func performMenuAction(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let action = WindowAction(rawValue: raw) else { return }
        windowManager.perform(action)
    }

    // MARK: Window / dialogs

    @objc func openSettings() {
        if settingsController == nil {
            settingsController = SettingsWindowController()
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsController?.showWindow(nil)
        settingsController?.window?.makeKeyAndOrderFront(nil)
    }

    /// Quits Ngotak and opens a fresh instance (useful after an Accessibility
    /// grant, which macOS ties to the ad-hoc-signed build identity).
    @objc func relaunch() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(
            at: URL(fileURLWithPath: Bundle.main.bundlePath),
            configuration: configuration) { _, _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    NSApp.terminate(nil)
                }
            }
    }

    @objc private func checkAccessibility() {
        if AXIsProcessTrusted() {
            let alert = NSAlert()
            alert.messageText = "Accessibility permission granted"
            alert.informativeText = "Ngotak can move and resize windows. If a specific app ignores snaps, try relaunching that app."
            alert.runModal()
        } else {
            presentAccessibilityAlert(revoked: false)
            AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        }
    }

    @objc private func showAbout() {
        let alert = NSAlert()
        alert.messageText = "Ngotak \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.3")"
        alert.informativeText = """
        A native macOS window manager inspired by Rectangle Pro.

        Snap windows with the keyboard, or hold ⌃⌥ while dragging a window to a screen edge or corner.

        Independent clean-room implementation. Not affiliated with Rectangle or Rectangle Pro.
        """
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
}
