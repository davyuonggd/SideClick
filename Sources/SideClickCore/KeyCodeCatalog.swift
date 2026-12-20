import Carbon.HIToolbox
import CoreGraphics
import Foundation

public enum KeyCodeCatalog {
    public static let leftBracket = UInt16(kVK_ANSI_LeftBracket)
    public static let rightBracket = UInt16(kVK_ANSI_RightBracket)
    public static let key9 = UInt16(kVK_ANSI_9)
    public static let key0 = UInt16(kVK_ANSI_0)
    public static let keypad1 = UInt16(kVK_ANSI_Keypad1)
    public static let keypad2 = UInt16(kVK_ANSI_Keypad2)
    public static let f11 = UInt16(kVK_F11)
    public static let f13 = UInt16(kVK_F13)
    public static let f14 = UInt16(kVK_F14)

    public static let leftArrow = UInt16(kVK_LeftArrow)
    public static let rightArrow = UInt16(kVK_RightArrow)
    public static let downArrow = UInt16(kVK_DownArrow)
    public static let upArrow = UInt16(kVK_UpArrow)

    public static let missionControl: UInt16 = 160
    public static let launchpad: UInt16 = 131

    public static let control = UInt16(kVK_Control)
    public static let rightControl = UInt16(kVK_RightControl)
    public static let shift = UInt16(kVK_Shift)
    public static let rightShift = UInt16(kVK_RightShift)
    public static let option = UInt16(kVK_Option)
    public static let rightOption = UInt16(kVK_RightOption)
    public static let command = UInt16(kVK_Command)
    public static let rightCommand = UInt16(kVK_RightCommand)

    public static let escape = UInt16(kVK_Escape)

    public struct PresetOption: Identifiable, Hashable, Sendable {
        public let id: String
        public let title: String
        public let action: ButtonAction

        public init(id: String, title: String, action: ButtonAction) {
            self.id = id
            self.title = title
            self.action = action
        }
    }

    public static let presets: [PresetOption] = [
        PresetOption(id: "leftBracket", title: "[ (PoE 2 Default M4)", action: .key(keyCode: leftBracket, modifiers: [], label: "[")),
        PresetOption(id: "rightBracket", title: "] (PoE 2 Default M5)", action: .key(keyCode: rightBracket, modifiers: [], label: "]")),
        PresetOption(id: "key9", title: "9", action: .key(keyCode: key9, modifiers: [], label: "9")),
        PresetOption(id: "key0", title: "0", action: .key(keyCode: key0, modifiers: [], label: "0")),
        PresetOption(id: "num1", title: "Numpad 1", action: .key(keyCode: keypad1, modifiers: [], label: "Numpad 1")),
        PresetOption(id: "num2", title: "Numpad 2", action: .key(keyCode: keypad2, modifiers: [], label: "Numpad 2")),
        PresetOption(id: "f13", title: "F13", action: .key(keyCode: f13, modifiers: [], label: "F13")),
        PresetOption(id: "f14", title: "F14", action: .key(keyCode: f14, modifiers: [], label: "F14")),
        PresetOption(id: "lctrl", title: "Left Control (Hold)", action: .modifierKey(keyCode: control, modifier: .control, label: "Left Control")),
        PresetOption(id: "lshift", title: "Left Shift (Hold)", action: .modifierKey(keyCode: shift, modifier: .shift, label: "Left Shift")),
        PresetOption(id: "lopt", title: "Left Option (Hold)", action: .modifierKey(keyCode: option, modifier: .option, label: "Left Option")),
        PresetOption(id: "universalBack", title: "Universal Back (Native Swipe)", action: .universalBack),
        PresetOption(id: "universalForward", title: "Universal Forward (Native Swipe)", action: .universalForward),
        PresetOption(id: "missionControl", title: "Mission Control", action: .missionControl),
        PresetOption(id: "appExpose", title: "App Exposé (App Windows)", action: .appExpose),
        PresetOption(id: "showDesktop", title: "Show Desktop", action: .showDesktop),
        PresetOption(id: "browserBack", title: "Browser Back (⌘[)", action: .browserBack),
        PresetOption(id: "browserForward", title: "Browser Forward (⌘])", action: .browserForward),
        PresetOption(id: "passThrough", title: "Pass Through", action: .passThrough)
    ]

    public static func modifierFlag(for keyCode: UInt16) -> ModifierFlags? {
        switch keyCode {
        case shift, rightShift:
            return .shift
        case control, rightControl:
            return .control
        case option, rightOption:
            return .option
        case command, rightCommand:
            return .command
        default:
            return nil
        }
    }

    public static func recordedAction(
        forKeyCode keyCode: UInt16,
        modifiers: ModifierFlags,
        matchedSystemAction: SystemAction? = nil
    ) -> ButtonAction {
        if keyCode == missionControl && modifiers.isEmpty {
            return .missionControl
        }
        if let matchedSystemAction {
            return matchedSystemAction.buttonAction
        }
        let keyLabel = label(for: keyCode)
        if let modifierFlag = modifierFlag(for: keyCode) {
            return .modifierKey(keyCode: keyCode, modifier: modifierFlag, label: keyLabel)
        }
        return .key(keyCode: keyCode, modifiers: modifiers, label: keyLabel)
    }

    public static func hardwareEventFlags(for keyCode: UInt16) -> CGEventFlags {
        switch keyCode {
        case leftArrow, rightArrow, downArrow, upArrow:
            return [.maskNumericPad, .maskSecondaryFn]
        case UInt16(kVK_F1), UInt16(kVK_F2), UInt16(kVK_F3), UInt16(kVK_F4),
             UInt16(kVK_F5), UInt16(kVK_F6), UInt16(kVK_F7), UInt16(kVK_F8),
             UInt16(kVK_F9), UInt16(kVK_F10), UInt16(kVK_F11), UInt16(kVK_F12),
             UInt16(kVK_F13), UInt16(kVK_F14), UInt16(kVK_F15), UInt16(kVK_F16),
             UInt16(kVK_F17), UInt16(kVK_F18), UInt16(kVK_F19),
             UInt16(kVK_Home), UInt16(kVK_End), UInt16(kVK_PageUp),
             UInt16(kVK_PageDown), UInt16(kVK_ForwardDelete),
             missionControl, launchpad:
            return [.maskSecondaryFn]
        default:
            return []
        }
    }

    public static func label(for keyCode: UInt16) -> String {
        labels[keyCode] ?? "Key \(keyCode)"
    }

    private static let labels: [UInt16: String] = [
        // Letters
        UInt16(kVK_ANSI_A): "A",
        UInt16(kVK_ANSI_B): "B",
        UInt16(kVK_ANSI_C): "C",
        UInt16(kVK_ANSI_D): "D",
        UInt16(kVK_ANSI_E): "E",
        UInt16(kVK_ANSI_F): "F",
        UInt16(kVK_ANSI_G): "G",
        UInt16(kVK_ANSI_H): "H",
        UInt16(kVK_ANSI_I): "I",
        UInt16(kVK_ANSI_J): "J",
        UInt16(kVK_ANSI_K): "K",
        UInt16(kVK_ANSI_L): "L",
        UInt16(kVK_ANSI_M): "M",
        UInt16(kVK_ANSI_N): "N",
        UInt16(kVK_ANSI_O): "O",
        UInt16(kVK_ANSI_P): "P",
        UInt16(kVK_ANSI_Q): "Q",
        UInt16(kVK_ANSI_R): "R",
        UInt16(kVK_ANSI_S): "S",
        UInt16(kVK_ANSI_T): "T",
        UInt16(kVK_ANSI_U): "U",
        UInt16(kVK_ANSI_V): "V",
        UInt16(kVK_ANSI_W): "W",
        UInt16(kVK_ANSI_X): "X",
        UInt16(kVK_ANSI_Y): "Y",
        UInt16(kVK_ANSI_Z): "Z",

        // Numbers
        UInt16(kVK_ANSI_0): "0",
        UInt16(kVK_ANSI_1): "1",
        UInt16(kVK_ANSI_2): "2",
        UInt16(kVK_ANSI_3): "3",
        UInt16(kVK_ANSI_4): "4",
        UInt16(kVK_ANSI_5): "5",
        UInt16(kVK_ANSI_6): "6",
        UInt16(kVK_ANSI_7): "7",
        UInt16(kVK_ANSI_8): "8",
        UInt16(kVK_ANSI_9): "9",

        // Punctuation & symbols
        UInt16(kVK_ANSI_LeftBracket): "[",
        UInt16(kVK_ANSI_RightBracket): "]",
        UInt16(kVK_ANSI_Backslash): "\\",
        UInt16(kVK_ANSI_Semicolon): ";",
        UInt16(kVK_ANSI_Quote): "'",
        UInt16(kVK_ANSI_Comma): ",",
        UInt16(kVK_ANSI_Period): ".",
        UInt16(kVK_ANSI_Slash): "/",
        UInt16(kVK_ANSI_Minus): "-",
        UInt16(kVK_ANSI_Equal): "=",
        UInt16(kVK_ANSI_Grave): "`",

        // Function keys
        UInt16(kVK_F1): "F1",
        UInt16(kVK_F2): "F2",
        UInt16(kVK_F3): "F3",
        UInt16(kVK_F4): "F4",
        UInt16(kVK_F5): "F5",
        UInt16(kVK_F6): "F6",
        UInt16(kVK_F7): "F7",
        UInt16(kVK_F8): "F8",
        UInt16(kVK_F9): "F9",
        UInt16(kVK_F10): "F10",
        UInt16(kVK_F11): "F11",
        UInt16(kVK_F12): "F12",
        UInt16(kVK_F13): "F13",
        UInt16(kVK_F14): "F14",
        UInt16(kVK_F15): "F15",
        UInt16(kVK_F16): "F16",
        UInt16(kVK_F17): "F17",
        UInt16(kVK_F18): "F18",
        UInt16(kVK_F19): "F19",

        // Keypad
        UInt16(kVK_ANSI_Keypad0): "Numpad 0",
        UInt16(kVK_ANSI_Keypad1): "Numpad 1",
        UInt16(kVK_ANSI_Keypad2): "Numpad 2",
        UInt16(kVK_ANSI_Keypad3): "Numpad 3",
        UInt16(kVK_ANSI_Keypad4): "Numpad 4",
        UInt16(kVK_ANSI_Keypad5): "Numpad 5",
        UInt16(kVK_ANSI_Keypad6): "Numpad 6",
        UInt16(kVK_ANSI_Keypad7): "Numpad 7",
        UInt16(kVK_ANSI_Keypad8): "Numpad 8",
        UInt16(kVK_ANSI_Keypad9): "Numpad 9",
        UInt16(kVK_ANSI_KeypadDecimal): "Numpad .",
        UInt16(kVK_ANSI_KeypadMultiply): "Numpad *",
        UInt16(kVK_ANSI_KeypadPlus): "Numpad +",
        UInt16(kVK_ANSI_KeypadClear): "Numpad Clear",
        UInt16(kVK_ANSI_KeypadDivide): "Numpad /",
        UInt16(kVK_ANSI_KeypadEnter): "Numpad Enter",
        UInt16(kVK_ANSI_KeypadMinus): "Numpad -",
        UInt16(kVK_ANSI_KeypadEquals): "Numpad =",

        // Special & navigation
        UInt16(kVK_Return): "Return",
        UInt16(kVK_Tab): "Tab",
        UInt16(kVK_Space): "Space",
        UInt16(kVK_Delete): "Delete",
        UInt16(kVK_ForwardDelete): "Forward Delete",
        UInt16(kVK_Escape): "Escape",
        UInt16(kVK_Home): "Home",
        UInt16(kVK_End): "End",
        UInt16(kVK_PageUp): "Page Up",
        UInt16(kVK_PageDown): "Page Down",
        UInt16(kVK_LeftArrow): "Left Arrow",
        UInt16(kVK_RightArrow): "Right Arrow",
        UInt16(kVK_DownArrow): "Down Arrow",
        UInt16(kVK_UpArrow): "Up Arrow",

        // Special macOS system keys
        missionControl: "Mission Control",
        launchpad: "Launchpad",

        // Modifiers
        UInt16(kVK_Control): "Left Control",
        UInt16(kVK_RightControl): "Right Control",
        UInt16(kVK_Shift): "Left Shift",
        UInt16(kVK_RightShift): "Right Shift",
        UInt16(kVK_Option): "Left Option",
        UInt16(kVK_RightOption): "Right Option",
        UInt16(kVK_Command): "Left Command",
        UInt16(kVK_RightCommand): "Right Command"
    ]
}
