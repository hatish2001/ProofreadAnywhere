import AppKit
import ApplicationServices
import Carbon.HIToolbox

enum TextCapture {
    static func requestAccessibility() {
        let promptKey = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options: [String: Any] = [promptKey: true]
        _ = AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    static func captureSelectedText() async -> String? {
        debugLog("AXIsProcessTrusted=\(AXIsProcessTrusted())")
        if let axText = axSelectedText(), !axText.isEmpty {
            debugLog("AX path got \(axText.count) chars")
            return axText
        }
        debugLog("AX path failed, trying clipboard fallback")
        return await clipboardCapture()
    }

    static func writeBack(original: String, corrected: String) async {
        let axOk = axSetSelectedText(corrected)
        debugLog("axSetSelectedText returned \(axOk)")
        if axOk {
            try? await Task.sleep(nanoseconds: 120_000_000)
            let readback = axSelectedText()
            debugLog("post-write readback: \(readback.map { String($0.prefix(40)) } ?? "nil")")
            // Some apps (Safari web content, Electron) report success without applying.
            // Only the original text surviving in the selection proves the write was ignored.
            if readback != original {
                return
            }
            debugLog("AX write ignored by app, falling back to paste")
        }
        await clipboardPaste(corrected)
    }

    // MARK: - Accessibility path

    private static func focusedElement() -> AXUIElement? {
        let systemWide = AXUIElementCreateSystemWide()

        var focusedAppRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(systemWide, kAXFocusedApplicationAttribute as CFString, &focusedAppRef) == .success,
              let focusedAppRef, CFGetTypeID(focusedAppRef) == AXUIElementGetTypeID() else {
            return nil
        }
        let app = focusedAppRef as! AXUIElement

        var focusedElementRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &focusedElementRef) == .success,
              let focusedElementRef, CFGetTypeID(focusedElementRef) == AXUIElementGetTypeID() else {
            return nil
        }
        return (focusedElementRef as! AXUIElement)
    }

    /// Screen rect of the current selection (AppKit bottom-left coordinates), or nil if unavailable.
    static func selectionScreenRect() -> NSRect? {
        guard let element = focusedElement() else { return nil }
        var rangeValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &rangeValue) == .success,
              let rangeValue, CFGetTypeID(rangeValue) == AXValueGetTypeID() else { return nil }
        var boundsValue: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(element, kAXBoundsForRangeParameterizedAttribute as CFString, rangeValue, &boundsValue) == .success,
              let boundsValue, CFGetTypeID(boundsValue) == AXValueGetTypeID() else { return nil }
        var rect = CGRect.zero
        guard AXValueGetValue(boundsValue as! AXValue, .cgRect, &rect), rect.width > 0 || rect.height > 0 else { return nil }
        // AX uses top-left-origin screen coordinates; AppKit uses bottom-left of the main screen.
        guard let mainScreen = NSScreen.screens.first else { return nil }
        let flippedY = mainScreen.frame.maxY - rect.origin.y - rect.height
        return NSRect(x: rect.origin.x, y: flippedY, width: rect.width, height: rect.height)
    }

    private static func axSelectedText() -> String? {
        guard let element = focusedElement() else { return nil }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextAttribute as CFString, &value) == .success else {
            return nil
        }
        return value as? String
    }

    private static func axSetSelectedText(_ text: String) -> Bool {
        guard let element = focusedElement() else { return false }
        return AXUIElementSetAttributeValue(element, kAXSelectedTextAttribute as CFString, text as CFTypeRef) == .success
    }

    // MARK: - Clipboard fallback (works even when the app exposes no AX text)

    private static func clipboardCapture() async -> String? {
        let pasteboard = NSPasteboard.general
        let savedString = pasteboard.string(forType: .string)
        let changeCountBefore = pasteboard.changeCount

        simulateKeystroke(keyCode: CGKeyCode(kVK_ANSI_C), flags: .maskCommand)

        var attempts = 0
        while pasteboard.changeCount == changeCountBefore && attempts < 30 {
            try? await Task.sleep(nanoseconds: 15_000_000)
            attempts += 1
        }

        let captured = (pasteboard.changeCount != changeCountBefore) ? pasteboard.string(forType: .string) : nil
        debugLog("clipboard fallback: changeCount \(changeCountBefore) -> \(pasteboard.changeCount), captured=\(captured?.count ?? -1) chars")

        pasteboard.clearContents()
        if let savedString {
            pasteboard.setString(savedString, forType: .string)
        }

        return captured
    }

    private static func clipboardPaste(_ text: String) async {
        try? await Task.sleep(nanoseconds: 250_000_000)
        let pasteboard = NSPasteboard.general
        let savedString = pasteboard.string(forType: .string)

        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)

        simulateKeystroke(keyCode: CGKeyCode(kVK_ANSI_V), flags: .maskCommand)
        debugLog("paste keystroke sent")

        try? await Task.sleep(nanoseconds: 600_000_000)

        pasteboard.clearContents()
        if let savedString {
            pasteboard.setString(savedString, forType: .string)
        }
    }

    private static func simulateKeystroke(keyCode: CGKeyCode, flags: CGEventFlags) {
        guard let source = CGEventSource(stateID: .combinedSessionState) else { return }
        let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true)
        down?.flags = flags
        let up = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
        up?.flags = flags
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }
}
