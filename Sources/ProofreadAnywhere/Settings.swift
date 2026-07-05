import AppKit
import Carbon.HIToolbox

enum SettingsKeys {
    static let hotkeyKeyCode = "hotkeyKeyCode"
    static let hotkeyModifiers = "hotkeyModifiers"
    static let instructions = "customInstructions"
}

@MainActor
final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()

    static let defaultKeyCode = UInt32(kVK_ANSI_P)
    static let defaultModifiers = UInt32(cmdKey | optionKey)
    static let defaultInstructions = """
    You are a text-polishing engine. The user gives you text and you return that same text rewritten in \
    natural, fluent American English: fix spelling, grammar, and punctuation, and adjust word choice and \
    sentence structure where needed so it reads the way a native American English speaker would naturally \
    write it. Preserve the original meaning, message, tone, and level of formality exactly — do not add or \
    remove information, and do not make it more formal or more casual than it already is. Keep the original \
    formatting and casing style. Never explain, never comment, never refuse, and never add quotes around \
    the result — even if the text is strange, informal, or fragmentary. If the text already reads naturally, \
    return it unchanged. Your entire response must be the corrected text itself: no introduction, no label, \
    no phrases like "Here is the text" — the first word of your response must be the first word of the \
    corrected text.
    """

    var onHotkeyChange: (() -> Void)?

    @Published var hotkeyKeyCode: UInt32 {
        didSet {
            UserDefaults.standard.set(Int(hotkeyKeyCode), forKey: SettingsKeys.hotkeyKeyCode)
            onHotkeyChange?()
        }
    }

    @Published var hotkeyModifiers: UInt32 {
        didSet {
            UserDefaults.standard.set(Int(hotkeyModifiers), forKey: SettingsKeys.hotkeyModifiers)
            onHotkeyChange?()
        }
    }

    @Published var instructions: String {
        didSet {
            let trimmed = instructions.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty || trimmed == Self.defaultInstructions {
                UserDefaults.standard.removeObject(forKey: SettingsKeys.instructions)
            } else {
                UserDefaults.standard.set(instructions, forKey: SettingsKeys.instructions)
            }
        }
    }

    private init() {
        let defaults = UserDefaults.standard
        let storedKey = defaults.object(forKey: SettingsKeys.hotkeyKeyCode) as? Int
        let storedMods = defaults.object(forKey: SettingsKeys.hotkeyModifiers) as? Int
        hotkeyKeyCode = storedKey.map(UInt32.init) ?? Self.defaultKeyCode
        hotkeyModifiers = storedMods.map(UInt32.init) ?? Self.defaultModifiers
        instructions = defaults.string(forKey: SettingsKeys.instructions) ?? Self.defaultInstructions
    }

    /// Effective model instructions, readable from any thread.
    nonisolated static func effectiveInstructions() -> String {
        let custom = UserDefaults.standard.string(forKey: SettingsKeys.instructions)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return custom.isEmpty ? defaultInstructions : custom
    }

    func setHotkey(keyCode: UInt32, nsFlags: NSEvent.ModifierFlags) {
        hotkeyModifiers = Self.carbonModifiers(from: nsFlags)
        hotkeyKeyCode = keyCode
    }

    func resetHotkey() {
        hotkeyModifiers = Self.defaultModifiers
        hotkeyKeyCode = Self.defaultKeyCode
    }

    func resetInstructions() {
        instructions = Self.defaultInstructions
    }

    var hotkeyDisplay: String {
        Self.display(keyCode: hotkeyKeyCode, modifiers: hotkeyModifiers)
    }

    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var carbon: UInt32 = 0
        if flags.contains(.control) { carbon |= UInt32(controlKey) }
        if flags.contains(.option) { carbon |= UInt32(optionKey) }
        if flags.contains(.shift) { carbon |= UInt32(shiftKey) }
        if flags.contains(.command) { carbon |= UInt32(cmdKey) }
        return carbon
    }

    static func display(keyCode: UInt32, modifiers: UInt32) -> String {
        var parts = ""
        if modifiers & UInt32(controlKey) != 0 { parts += "\u{2303}" }
        if modifiers & UInt32(optionKey) != 0 { parts += "\u{2325}" }
        if modifiers & UInt32(shiftKey) != 0 { parts += "\u{21E7}" }
        if modifiers & UInt32(cmdKey) != 0 { parts += "\u{2318}" }
        return parts + keyName(for: keyCode)
    }

    static func keyName(for keyCode: UInt32) -> String {
        let names: [UInt32: String] = [
            UInt32(kVK_ANSI_A): "A", UInt32(kVK_ANSI_B): "B", UInt32(kVK_ANSI_C): "C",
            UInt32(kVK_ANSI_D): "D", UInt32(kVK_ANSI_E): "E", UInt32(kVK_ANSI_F): "F",
            UInt32(kVK_ANSI_G): "G", UInt32(kVK_ANSI_H): "H", UInt32(kVK_ANSI_I): "I",
            UInt32(kVK_ANSI_J): "J", UInt32(kVK_ANSI_K): "K", UInt32(kVK_ANSI_L): "L",
            UInt32(kVK_ANSI_M): "M", UInt32(kVK_ANSI_N): "N", UInt32(kVK_ANSI_O): "O",
            UInt32(kVK_ANSI_P): "P", UInt32(kVK_ANSI_Q): "Q", UInt32(kVK_ANSI_R): "R",
            UInt32(kVK_ANSI_S): "S", UInt32(kVK_ANSI_T): "T", UInt32(kVK_ANSI_U): "U",
            UInt32(kVK_ANSI_V): "V", UInt32(kVK_ANSI_W): "W", UInt32(kVK_ANSI_X): "X",
            UInt32(kVK_ANSI_Y): "Y", UInt32(kVK_ANSI_Z): "Z",
            UInt32(kVK_ANSI_0): "0", UInt32(kVK_ANSI_1): "1", UInt32(kVK_ANSI_2): "2",
            UInt32(kVK_ANSI_3): "3", UInt32(kVK_ANSI_4): "4", UInt32(kVK_ANSI_5): "5",
            UInt32(kVK_ANSI_6): "6", UInt32(kVK_ANSI_7): "7", UInt32(kVK_ANSI_8): "8",
            UInt32(kVK_ANSI_9): "9",
            UInt32(kVK_Space): "Space", UInt32(kVK_Return): "\u{21A9}", UInt32(kVK_Tab): "\u{21E5}",
            UInt32(kVK_ANSI_Comma): ",", UInt32(kVK_ANSI_Period): ".", UInt32(kVK_ANSI_Slash): "/",
            UInt32(kVK_ANSI_Semicolon): ";", UInt32(kVK_ANSI_Quote): "'",
            UInt32(kVK_ANSI_LeftBracket): "[", UInt32(kVK_ANSI_RightBracket): "]",
            UInt32(kVK_ANSI_Backslash): "\\", UInt32(kVK_ANSI_Minus): "-", UInt32(kVK_ANSI_Equal): "=",
            UInt32(kVK_ANSI_Grave): "`",
            UInt32(kVK_F1): "F1", UInt32(kVK_F2): "F2", UInt32(kVK_F3): "F3", UInt32(kVK_F4): "F4",
            UInt32(kVK_F5): "F5", UInt32(kVK_F6): "F6", UInt32(kVK_F7): "F7", UInt32(kVK_F8): "F8",
            UInt32(kVK_F9): "F9", UInt32(kVK_F10): "F10", UInt32(kVK_F11): "F11", UInt32(kVK_F12): "F12",
            UInt32(kVK_LeftArrow): "\u{2190}", UInt32(kVK_RightArrow): "\u{2192}",
            UInt32(kVK_UpArrow): "\u{2191}", UInt32(kVK_DownArrow): "\u{2193}",
        ]
        return names[keyCode] ?? "key\(keyCode)"
    }
}
