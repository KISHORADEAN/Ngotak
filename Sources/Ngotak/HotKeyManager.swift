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
        installHandlerIfNeeded()
        for (action, shortcut) in shortcuts {
            guard shortcut.hasRequiredModifier else { continue }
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
            }
        }
    }

    private func unregisterAll() {
        for reference in hotKeyRefs {
            UnregisterEventHotKey(reference)
        }
        hotKeyRefs.removeAll()
        actions.removeAll()
    }

    private func installHandlerIfNeeded() {
        guard handler == nil else { return }
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                      eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData -> OSStatus in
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
    }

    private func handle(id: UInt32) {
        guard let action = actions[id] else { return }
        DispatchQueue.main.async { [weak self] in
            self?.onAction?(action)
        }
    }
}
