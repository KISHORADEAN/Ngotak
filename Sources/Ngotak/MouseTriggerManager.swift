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
    private var keyMonitor: Any?
    private var localKeyMonitor: Any?
    private var modifierPressTimes: [UInt: Date] = [:]
    private var activeModifiers: NSEvent.ModifierFlags = []
    private var hasFiredForCurrentPress: Set<UInt> = []
    private var holdTimer: Timer?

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
            // A held modifier combo must not fire once the user starts a real
            // hotkey (⌃⌥ then ←). Key presses cancel the pending hold and mark
            // the combo as consumed until the modifiers are released.
            keyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] _ in
                self?.cancelModifierHold()
            }
            localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                self?.cancelModifierHold()
                return event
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
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        if let monitor = localKeyMonitor {
            NSEvent.removeMonitor(monitor)
            localKeyMonitor = nil
        }
        modifierPressTimes.removeAll()
        activeModifiers = []
        hasFiredForCurrentPress.removeAll()
        holdTimer?.invalidate()
        holdTimer = nil
    }

    func restart() {
        start()
    }

    private func handleMouseEvent(_ event: NSEvent) {
        let buttonNumber = event.buttonNumber
        let isDown = event.type == .otherMouseDown || event.type == .rightMouseDown

        // We only care about button down events
        guard isDown else { return }

        // Button mapping: shortcuts use 2=right, 3=middle, 4=button4, 5=button5...
        // NSEvent delivers otherMouse* with a 0-based buttonNumber for buttons ≥3
        // (middle = 0, button4 = 1, ...), hence the +3 shift here.
        let shortcutButtonNumber: Int
        if event.type == .rightMouseDown {
            // Right click - only trigger if enabled
            guard ConfigStore.shared.config.rightClickTriggerEnabled else { return }
            shortcutButtonNumber = 2
        } else {
            // otherMouseDown: buttonNumber 0 is actually middle (button 3), 1 is button4, etc.
            shortcutButtonNumber = buttonNumber + 3
        }

        let modifiers = event.modifierFlags.intersection(Shortcut.relevantModifiers)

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
            let key = String(activeCombo.rawValue)
            if now.timeIntervalSince(comboPressTime) >= config.modifierOnlyDelay {
                fireIfStillHeld(combo: activeCombo, comboKey: key, config: config)
            } else {
                // No more flagsChanged events arrive while modifiers are held, so
                // the hold-time check would never re-run on its own. Schedule a
                // one-shot timer for when the delay elapses (re-validated on fire).
                scheduleHoldTimer(combo: activeCombo, comboKey: key,
                                  fireAt: comboPressTime.addingTimeInterval(config.modifierOnlyDelay))
            }
        } else {
            holdTimer?.invalidate()
            holdTimer = nil
        }

        // Clean up released modifiers
        for modifier in [NSEvent.ModifierFlags.control, .option, .shift, .command]
        where released.contains(modifier) {
            modifierPressTimes.removeValue(forKey: modifier.rawValue)
            hasFiredForCurrentPress.remove(modifier.rawValue)
        }

        // Once every modifier is released, all combos may fire again. Combo
        // raw values never match single-flag raws, so the per-modifier
        // cleanup above could never clear them — combos fired only once.
        if modifierFlags.isEmpty {
            hasFiredForCurrentPress.removeAll()
        }

        activeModifiers = modifierFlags
    }

    private func cancelModifierHold() {
        holdTimer?.invalidate()
        holdTimer = nil
        guard !activeModifiers.isEmpty else { return }
        // Remember the currently held combo so the pending timer cannot fire
        // after the key press. Released modifiers are cleaned up as usual.
        hasFiredForCurrentPress.insert(activeModifiers.rawValue)
    }

    private func scheduleHoldTimer(combo: NSEvent.ModifierFlags, comboKey: String, fireAt: Date) {
        holdTimer?.invalidate()
        let delay = max(0.05, fireAt.timeIntervalSinceNow)
        holdTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            self?.fireIfStillHeld(combo: combo, comboKey: comboKey,
                                  config: ConfigStore.shared.config)
        }
    }

    private func fireIfStillHeld(combo: NSEvent.ModifierFlags, comboKey: String, config: Config) {
        guard !hasFiredForCurrentPress.contains(combo.rawValue),
              activeModifiers == combo else { return }
        if let actionRaw = config.modifierOnlyTriggers[comboKey],
           let action = WindowAction(rawValue: actionRaw) {
            hasFiredForCurrentPress.insert(combo.rawValue)
            DispatchQueue.main.async { [weak self] in
                self?.onAction?(action)
            }
        }
    }
}
