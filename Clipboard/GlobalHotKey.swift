import Carbon
import Foundation

/// Control-Option-V via Carbon `RegisterEventHotKey`.
/// This is a system hotkey, not a keyboard event tap, so it does not request Input Monitoring.
final class GlobalHotKey {
    var onPress: () -> Void = {}

    private var hotKeyRef: EventHotKeyRef?
    private var eventHandler: EventHandlerRef?

    /// Returns `noErr` when the shortcut is registered. Any other status means it is unavailable.
    func registerControlOptionV() -> OSStatus {
        unregister()

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        var installedHandler: EventHandlerRef?
        let selfPointer = Unmanaged.passUnretained(self).toOpaque()
        let installStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, userData -> OSStatus in
                guard let userData else { return noErr }
                let hotKey = Unmanaged<GlobalHotKey>.fromOpaque(userData).takeUnretainedValue()
                DispatchQueue.main.async {
                    hotKey.onPress()
                }
                return noErr
            },
            1,
            &eventType,
            selfPointer,
            &installedHandler
        )
        eventHandler = installedHandler
        if installStatus != noErr {
            unregister()
            return installStatus
        }

        let hotKeyID = EventHotKeyID(signature: OSType(0x434C_5056), id: 1) // 'CLPV'
        var registeredHotKey: EventHotKeyRef?
        let registerStatus = RegisterEventHotKey(
            UInt32(kVK_ANSI_V),
            UInt32(controlKey | optionKey),
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &registeredHotKey
        )
        hotKeyRef = registeredHotKey
        if registerStatus != noErr {
            unregister()
        }
        return registerStatus
    }

    func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        if let eventHandler {
            RemoveEventHandler(eventHandler)
            self.eventHandler = nil
        }
    }

    deinit {
        unregister()
    }
}
