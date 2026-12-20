import CoreGraphics
import Foundation

public enum MouseButton: String, Hashable, Codable, Sendable, CaseIterable, Identifiable {
    case button4
    case button5

    public var id: String { rawValue }

    public var cgButtonNumber: Int64 {
        switch self {
        case .button4: return 3
        case .button5: return 4
        }
    }

    public var displayName: String {
        switch self {
        case .button4: return "Mouse 4 (Back)"
        case .button5: return "Mouse 5 (Forward)"
        }
    }

    public var shortName: String {
        switch self {
        case .button4: return "Mouse 4"
        case .button5: return "Mouse 5"
        }
    }

    public init?(cgButtonNumber: Int64) {
        switch cgButtonNumber {
        case 3: self = .button4
        case 4: self = .button5
        default: return nil
        }
    }
}

public struct ModifierFlags: OptionSet, Hashable, Codable, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static let command = ModifierFlags(rawValue: 1 << 0)
    public static let shift = ModifierFlags(rawValue: 1 << 1)
    public static let option = ModifierFlags(rawValue: 1 << 2)
    public static let control = ModifierFlags(rawValue: 1 << 3)

    public var displayPrefix: String {
        var result = ""
        if contains(.control) { result += "⌃" }
        if contains(.option) { result += "⌥" }
        if contains(.shift) { result += "⇧" }
        if contains(.command) { result += "⌘" }
        return result
    }

    public var cgEventFlags: CGEventFlags {
        var flags: CGEventFlags = []
        if contains(.command) { flags.insert(.maskCommand) }
        if contains(.shift) { flags.insert(.maskShift) }
        if contains(.option) { flags.insert(.maskAlternate) }
        if contains(.control) { flags.insert(.maskControl) }
        return flags
    }
}

public enum ButtonAction: Hashable, Codable, Sendable {
    case passThrough
    case browserBack
    case browserForward
    case key(keyCode: UInt16, modifiers: ModifierFlags, label: String)
    case modifierKey(keyCode: UInt16, modifier: ModifierFlags, label: String)

    public var displayName: String {
        switch self {
        case .passThrough:
            return "Pass Through"
        case .browserBack:
            return "Browser Back (⌘[)"
        case .browserForward:
            return "Browser Forward (⌘])"
        case let .key(_, modifiers, label):
            return "\(modifiers.displayPrefix)\(label)"
        case let .modifierKey(_, _, label):
            return "\(label) (Hold)"
        }
    }

    public var shortDescription: String {
        switch self {
        case .passThrough:
            return "Pass Through"
        case .browserBack:
            return "⌘["
        case .browserForward:
            return "⌘]"
        case let .key(_, modifiers, label):
            return "\(modifiers.displayPrefix)\(label)"
        case let .modifierKey(_, _, label):
            return label
        }
    }
}

public struct FrontmostAppInfo: Hashable, Codable, Sendable, Identifiable {
    public let bundleIdentifier: String?
    public let processName: String
    public let localizedName: String

    public var id: String {
        bundleIdentifier ?? processName
    }

    public init(bundleIdentifier: String?, processName: String, localizedName: String) {
        self.bundleIdentifier = bundleIdentifier
        self.processName = processName
        self.localizedName = localizedName
    }

    public var displayTitle: String {
        if !localizedName.isEmpty {
            return localizedName
        }
        if !processName.isEmpty {
            return processName
        }
        return bundleIdentifier ?? "Unknown App"
    }
}

public struct SimpleMapping: Hashable, Codable, Sendable {
    public var button4Action: ButtonAction
    public var button5Action: ButtonAction

    public init(button4Action: ButtonAction, button5Action: ButtonAction) {
        self.button4Action = button4Action
        self.button5Action = button5Action
    }

    public func action(for button: MouseButton) -> ButtonAction {
        switch button {
        case .button4: return button4Action
        case .button5: return button5Action
        }
    }

    public mutating func setAction(_ action: ButtonAction, for button: MouseButton) {
        switch button {
        case .button4: button4Action = action
        case .button5: button5Action = action
        }
    }
}

public struct AppProfile: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var name: String
    public var matchBundleID: String
    public var matchProcessKeywords: [String]
    public var isEnabled: Bool
    public var button4Action: ButtonAction
    public var button5Action: ButtonAction

    public init(
        id: UUID = UUID(),
        name: String,
        matchBundleID: String = "",
        matchProcessKeywords: [String] = [],
        isEnabled: Bool = true,
        button4Action: ButtonAction,
        button5Action: ButtonAction
    ) {
        self.id = id
        self.name = name
        self.matchBundleID = matchBundleID
        self.matchProcessKeywords = matchProcessKeywords
        self.isEnabled = isEnabled
        self.button4Action = button4Action
        self.button5Action = button5Action
    }

    public func action(for button: MouseButton) -> ButtonAction {
        switch button {
        case .button4: return button4Action
        case .button5: return button5Action
        }
    }

    public mutating func setAction(_ action: ButtonAction, for button: MouseButton) {
        switch button {
        case .button4: button4Action = action
        case .button5: button5Action = action
        }
    }

    public func matches(_ app: FrontmostAppInfo) -> Bool {
        let trimmedBundleID = matchBundleID.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !trimmedBundleID.isEmpty,
           let appBundleID = app.bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
           appBundleID == trimmedBundleID {
            return true
        }

        let haystacks = [
            app.localizedName.lowercased(),
            app.processName.lowercased(),
            (app.bundleIdentifier ?? "").lowercased()
        ]

        for rawKeyword in matchProcessKeywords {
            let keyword = rawKeyword.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !keyword.isEmpty else { continue }
            if haystacks.contains(where: { $0.contains(keyword) }) {
                return true
            }
        }

        return false
    }
}

public struct AppConfiguration: Hashable, Codable, Sendable {
    public var isEnabled: Bool
    public var forceGlobalOverride: Bool
    public var globalOverrideMapping: SimpleMapping
    public var defaultMapping: SimpleMapping
    public var appProfiles: [AppProfile]

    public init(
        isEnabled: Bool = true,
        forceGlobalOverride: Bool = false,
        globalOverrideMapping: SimpleMapping,
        defaultMapping: SimpleMapping,
        appProfiles: [AppProfile]
    ) {
        self.isEnabled = isEnabled
        self.forceGlobalOverride = forceGlobalOverride
        self.globalOverrideMapping = globalOverrideMapping
        self.defaultMapping = defaultMapping
        self.appProfiles = appProfiles
    }

    public static func makeDefault() -> AppConfiguration {
        let poe2Profile = AppProfile(
            name: "Path of Exile 2",
            matchBundleID: "",
            matchProcessKeywords: ["path of exile", "pathofexile", "poe2"],
            isEnabled: true,
            button4Action: .key(
                keyCode: KeyCodeCatalog.leftBracket,
                modifiers: [],
                label: KeyCodeCatalog.label(for: KeyCodeCatalog.leftBracket)
            ),
            button5Action: .key(
                keyCode: KeyCodeCatalog.rightBracket,
                modifiers: [],
                label: KeyCodeCatalog.label(for: KeyCodeCatalog.rightBracket)
            )
        )

        return AppConfiguration(
            isEnabled: true,
            forceGlobalOverride: false,
            globalOverrideMapping: SimpleMapping(
                button4Action: .key(
                    keyCode: KeyCodeCatalog.leftBracket,
                    modifiers: [],
                    label: KeyCodeCatalog.label(for: KeyCodeCatalog.leftBracket)
                ),
                button5Action: .key(
                    keyCode: KeyCodeCatalog.rightBracket,
                    modifiers: [],
                    label: KeyCodeCatalog.label(for: KeyCodeCatalog.rightBracket)
                )
            ),
            defaultMapping: SimpleMapping(
                button4Action: .browserBack,
                button5Action: .browserForward
            ),
            appProfiles: [poe2Profile]
        )
    }
}
