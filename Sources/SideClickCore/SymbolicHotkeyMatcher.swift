import Foundation

public enum SymbolicHotkeyMatcher {
    private struct Definition {
        let id: String
        let action: SystemAction
        let defaultKeyCode: UInt16
        let defaultModifiers: ModifierFlags
    }

    private static let definitions: [Definition] = [
        Definition(
            id: "32",
            action: .missionControl,
            defaultKeyCode: KeyCodeCatalog.upArrow,
            defaultModifiers: .control
        ),
        Definition(
            id: "33",
            action: .appExpose,
            defaultKeyCode: KeyCodeCatalog.downArrow,
            defaultModifiers: .control
        ),
        Definition(
            id: "36",
            action: .showDesktop,
            defaultKeyCode: KeyCodeCatalog.f11,
            defaultModifiers: []
        )
    ]

    public static func modifiers(fromSymbolicRawFlags rawFlags: Int) -> ModifierFlags {
        var result: ModifierFlags = []
        if (rawFlags & 0x20000) != 0 { result.insert(.shift) }
        if (rawFlags & 0x40000) != 0 { result.insert(.control) }
        if (rawFlags & 0x80000) != 0 { result.insert(.option) }
        if (rawFlags & 0x100000) != 0 { result.insert(.command) }
        return result
    }

    public static func matchSystemAction(
        keyCode: UInt16,
        modifiers: ModifierFlags,
        symbolicHotKeys: [String: Any]?
    ) -> SystemAction? {
        guard let symbolicHotKeys else { return nil }

        for definition in definitions {
            if let entry = symbolicHotKeys[definition.id] as? [String: Any] {
                if let enabled = (entry["enabled"] as? NSNumber)?.boolValue, !enabled {
                    continue
                }

                if let value = entry["value"] as? [String: Any],
                   let parameters = value["parameters"] as? [Any],
                   parameters.count >= 3,
                   let entryKeyCode = (parameters[1] as? NSNumber)?.intValue,
                   let entryRawFlags = (parameters[2] as? NSNumber)?.intValue {
                    if entryKeyCode >= 0 && entryKeyCode < 65535 {
                        if UInt16(entryKeyCode) == keyCode && Self.modifiers(fromSymbolicRawFlags: entryRawFlags) == modifiers {
                            return definition.action
                        }
                    }
                    continue
                }

                if definition.defaultKeyCode == keyCode && definition.defaultModifiers == modifiers {
                    return definition.action
                }
            } else if definition.defaultKeyCode == keyCode && definition.defaultModifiers == modifiers {
                return definition.action
            }
        }

        return nil
    }

    public static func matchCurrentSystemAction(
        keyCode: UInt16,
        modifiers: ModifierFlags
    ) -> SystemAction? {
        let symbolicHotKeys = UserDefaults(suiteName: "com.apple.symbolichotkeys")?
            .dictionary(forKey: "AppleSymbolicHotKeys")
        return matchSystemAction(
            keyCode: keyCode,
            modifiers: modifiers,
            symbolicHotKeys: symbolicHotKeys
        )
    }
}
