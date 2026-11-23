import AppKit
import Carbon.HIToolbox

/// Registers system-wide hotkeys with the Carbon hotkey API.
final class HotKeyManager {
    static let shared = HotKeyManager()

    var onAction: ((WindowAction) -> Void)?

    private var handler: EventHandlerRef?
    private var hotKeyRefs: [EventHotKeyRef] = []
    private var actions: [UInt32: WindowAction] = [:]
    private var nextID: UInt32 = 1

    private init() {}

    func register(shortcuts: [(WindowAction, Shortcut)]) {
        unregisterAll()
        guard installHandlerIfNeeded() else { return }
        var seen = Set<String>()
        for (action, shortcut) in shortcuts {
            // Mouse-button bindings are not keyboard hotkeys; MouseTriggerManager owns them.
            guard shortcut.mouseButton == nil else { continue }
            // Mirror what the settings recorder accepts: function keys and, when
            // allowAnyShortcut is on, bare keys are valid too. hasRequiredModifier
            // alone let the recorder save shortcuts that never registered.
            let config = ConfigStore.shared.config
            guard shortcut.hasRequiredModifier || shortcut.isFunctionKey
                || config.allowAnyShortcut else { continue }
            let combo = "\(shortcut.keyCode):\(shortcut.carbonModifiers)"
            guard seen.insert(combo).inserted else {
                // Same combo bound to two actions (e.g. via config import):
                // first wins; the loser would otherwise both fire on one keypress.
                print("Ngotak: duplicate hotkey combo skipped for \(action.rawValue)")
                continue
            }
            let id = nextID
            nextID += 1
            let hotKeyID = EventHotKeyID(signature: OSType(0x4E47_544B), id: id) // 'NGTK'
            var reference: EventHotKeyRef?
            let status = RegisterEventHotKey(UInt32(shortcut.keyCode),
                                             shortcut.carbonModifiers,
                                             hotKeyID,
                                             GetApplicationEventTarget(),
                                             0,
                                             &reference)
            if status == noErr, let reference {
                hotKeyRefs.append(reference)
                actions[id] = action
            } else {
                print("Ngotak: hotkey registration failed for \(action.rawValue) (status \(status))")
            }
        }
        print("Ngotak: registered \(hotKeyRefs.count) hotkeys")
    }

    func unregisterAll() {
        for reference in hotKeyRefs {
            UnregisterEventHotKey(reference)
        }
        hotKeyRefs.removeAll()
        actions.removeAll()
    }

    @discardableResult
    private func installHandlerIfNeeded() -> Bool {
        guard handler == nil else { return true }
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                      eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, userData -> OSStatus in
            guard let event, let userData else { return noErr }
            let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(event,
                                           EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID),
                                           nil,
                                           MemoryLayout<EventHotKeyID>.size,
                                           nil,
                                           &hotKeyID)
            if status == noErr {
                manager.handle(id: hotKeyID.id)
            }
            return noErr
        }, 1, &eventType, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard status == noErr else {
            // Every hotkey would "register" yet none would ever fire; fail loudly.
            print("Ngotak: hotkey handler install failed (status \(status)); global hotkeys disabled")
            return false
        }
        return true
    }

    private func handle(id: UInt32) {
        guard let action = actions[id] else { return }
        print("Ngotak: hotkey fired: \(action.rawValue)")
        // Carbon delivers on its own dispatch context; the main-queue hop
        // was not draining in this process, silencing actions.
        onAction?(action)
    }
}
