import Carbon.HIToolbox
import AppKit

final class HotkeyManager {
    static var shared: HotkeyManager?

    private var hotKeyRef: EventHotKeyRef?
    private var handlerInstalled = false
    private let callback: () -> Void

    init(callback: @escaping () -> Void) {
        self.callback = callback
        HotkeyManager.shared = self
    }

    func register(keyCode: UInt32, modifiers: UInt32) {
        installHandlerIfNeeded()

        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }

        let hotKeyID = EventHotKeyID(signature: OSType(0x50524466), id: 1)
        let status = RegisterEventHotKey(keyCode, modifiers, hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
        debugLog("registered hotkey keyCode=\(keyCode) modifiers=\(modifiers) status=\(status)")
    }

    private func installHandlerIfNeeded() {
        guard !handlerInstalled else { return }
        handlerInstalled = true

        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: OSType(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { (_, eventRef, _) -> OSStatus in
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(
                eventRef,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            if status == noErr && hotKeyID.id == 1 {
                HotkeyManager.shared?.callback()
            }
            return noErr
        }, 1, &eventType, nil, nil)
    }
}
