import AppKit
import ApplicationServices

final class AppDelegate: NSObject, NSApplicationDelegate {

    private let store = ConfigStore.shared
    private let windowManager = WindowManager()
    private let layoutStore = LayoutStore.shared
    private var dragSnap: DragSnapManager?
    private var statusItem: NSStatusItem?
    private var settingsController: SettingsWindowController?
    private var todoController: TodoWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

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
        }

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

        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)

        // A menu-bar-only app with no window looks like it failed to launch.
        // Show Settings on every manual launch; the login item passes
        // --background so it starts quietly.
        let launchedInBackground = CommandLine.arguments.contains("--background")
        if !launchedInBackground {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                self?.openSettings()
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettings()
        return true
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

        let permissionItem = NSMenuItem(title: "Check Accessibility Permission…",
                                        action: #selector(checkAccessibility),
                                        keyEquivalent: "")
        permissionItem.target = self
        menu.addItem(permissionItem)

        let aboutItem = NSMenuItem(title: "About Ngotak",
                                   action: #selector(showAbout),
                                   keyEquivalent: "")
        aboutItem.target = self
        menu.addItem(aboutItem)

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

    @objc private func checkAccessibility() {
        if AXIsProcessTrusted() {
            let alert = NSAlert()
            alert.messageText = "Accessibility permission granted"
            alert.informativeText = "Ngotak can move and resize windows. If a specific app ignores snaps, try relaunching that app."
            alert.runModal()
        } else {
            let alert = NSAlert()
            alert.messageText = "Accessibility permission required"
            alert.informativeText = "Open System Settings → Privacy & Security → Accessibility and enable Ngotak, then relaunch Ngotak."
            alert.addButton(withTitle: "Open Settings")
            alert.addButton(withTitle: "Later")
            if alert.runModal() == .alertFirstButtonReturn {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
            }
            AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        }
    }

    @objc private func showAbout() {
        let alert = NSAlert()
        alert.messageText = "Ngotak 1.2"
        alert.informativeText = """
        A native macOS window manager inspired by Rectangle Pro.

        Snap windows with the keyboard, or hold ⌃⌥ while dragging a window to a screen edge or corner.

        Independent clean-room implementation. Not affiliated with Rectangle or Rectangle Pro.
        """
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
}
