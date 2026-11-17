import AppKit

/// Monitors global mouse events for mouse button triggers and modifier-only triggers.
///
/// `NSEvent.ModifierFlags` is not `Hashable`, so modifier combinations are keyed
/// by their raw `UInt` value everywhere in this file.
final class MouseTriggerManager {
    static let shared = MouseTriggerManager()

    var onAction: ((WindowAction) -> Void)?
    var onModifierOnlyTrigger: ((NSEvent.ModifierFlags) -> Void)?

    private var mouseMonitor: Any?
    private var flagsMonitor: Any?
    private var modifierPressTimes: [UInt: Date] = [:]
    private var activeModifiers: NSEvent.ModifierFlags = []
    private var hasFiredForCurrentPress: Set<UInt> = []

    private init() {}

    func start() {
        stop()

        guard ConfigStore.shared.config.mouseTriggersEnabled else { return }

        // Monitor mouse button events (buttons 3+ via otherMouseDown/Up, right click via rightMouseDown/Up)
        mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.otherMouseDown, .otherMouseUp, .rightMouseDown, .rightMouseUp]) { [weak self] event in
            self?.handleMouseEvent(event)
        }

        // Monitor modifier flag changes for modifier-only triggers
        if ConfigStore.shared.config.modifierOnlyEnabled {
            flagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
                self?.handleFlagsChanged(event)
            }
        }
    }

    func stop() {
        if let monitor = mouseMonitor {
            NSEvent.removeMonitor(monitor)
            mouseMonitor = nil
        }
        if let monitor = flagsMonitor {
            NSEvent.removeMonitor(monitor)
            self.flagsMonitor = nil
        }
        modifierPressTimes.removeAll()
        activeModifiers = []
        hasFiredForCurrentPress.removeAll()
    }

    func restart() {
        start()
    }

    private func handleMouseEvent(_ event: NSEvent) {
        let buttonNumber = event.buttonNumber
        let isDown = event.type == .otherMouseDown || event.type == .rightMouseDown

        // We only care about button down events
        guard isDown else { return }

        // Button mapping: 0=left, 1=right, 2=middle, 3=button4, 4=button5, etc.
        // NSEvent uses: left=0, right=1, middle=2 (for otherMouse), then 3, 4, 5...
        // For shortcuts we use: 1=left, 2=right, 3=middle, 4=button4, 5=button5...
        let shortcutButtonNumber: Int
        if event.type == .rightMouseDown {
            // Right click - only trigger if enabled
            guard ConfigStore.shared.config.rightClickTriggerEnabled else { return }
            shortcutButtonNumber = 2
        } else {
            // otherMouseDown: buttonNumber 0 is actually middle (button 3), 1 is button4, etc.
            shortcutButtonNumber = buttonNumber + 3
        }

        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

        // Look up matching shortcut
        let config = ConfigStore.shared.config
        for (actionRaw, shortcut) in config.shortcuts {
            if shortcut.mouseButton == shortcutButtonNumber && shortcut.flags == modifiers {
                if let action = WindowAction(rawValue: actionRaw) {
                    DispatchQueue.main.async { [weak self] in
                        self?.onAction?(action)
                    }
                    return
                }
            }
        }
    }

    private func handleFlagsChanged(_ event: NSEvent) {
        let config = ConfigStore.shared.config
        guard config.modifierOnlyEnabled else { return }

        let currentModifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let modifierFlags = currentModifiers.intersection([.control, .option, .shift, .command])

        // Check which modifiers were pressed/released
        let newlyPressed = modifierFlags.subtracting(activeModifiers)
        let released = activeModifiers.subtracting(modifierFlags)

        let now = Date()

        // Track press times for newly pressed modifiers
        for modifier in [NSEvent.ModifierFlags.control, .option, .shift, .command] {
            if newlyPressed.contains(modifier) {
                modifierPressTimes[modifier.rawValue] = now
                hasFiredForCurrentPress.remove(modifier.rawValue)
            }
        }

        // Check for modifier combinations that should trigger
        let activeCombo = modifierFlags
        if !activeCombo.isEmpty {
            // Hold time = oldest press among the currently active modifiers
            var comboPressTime = now
            for modifier in [NSEvent.ModifierFlags.control, .option, .shift, .command]
            where activeCombo.contains(modifier) {
                if let press = modifierPressTimes[modifier.rawValue], press < comboPressTime {
                    comboPressTime = press
                }
            }
            if now.timeIntervalSince(comboPressTime) >= config.modifierOnlyDelay {
                if !hasFiredForCurrentPress.contains(activeCombo.rawValue) {
                    // Check if this combo is configured
                    let key = String(activeCombo.rawValue)
                    if let actionRaw = config.modifierOnlyTriggers[key],
                       let action = WindowAction(rawValue: actionRaw) {
                        hasFiredForCurrentPress.insert(activeCombo.rawValue)
                        DispatchQueue.main.async { [weak self] in
                            self?.onAction?(action)
                        }
                    }
                }
            }
        }

        // Clean up released modifiers
        for modifier in [NSEvent.ModifierFlags.control, .option, .shift, .command]
        where released.contains(modifier) {
            modifierPressTimes.removeValue(forKey: modifier.rawValue)
            hasFiredForCurrentPress.remove(modifier.rawValue)
        }

        activeModifiers = modifierFlags
    }
}
