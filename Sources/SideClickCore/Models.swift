import CoreGraphics
import Foundation

public struct MouseButton: Hashable, Codable, Sendable, Identifiable, Comparable {
    public static let minCGButtonNumber: Int64 = 2
    public static let maxCGButtonNumber: Int64 = 31

    public let cgButtonNumber: Int64

    public var id: Int64 { cgButtonNumber }

    public var displayNumber: Int {
        Int(cgButtonNumber) + 1
    }

    public static let middle = MouseButton(uncheckedCGButtonNumber: 2)
    public static let button4 = MouseButton(uncheckedCGButtonNumber: 3)
    public static let button5 = MouseButton(uncheckedCGButtonNumber: 4)
    public static let button6 = MouseButton(uncheckedCGButtonNumber: 5)
    public static let button7 = MouseButton(uncheckedCGButtonNumber: 6)
    public static let button8 = MouseButton(uncheckedCGButtonNumber: 7)
    public static let button9 = MouseButton(uncheckedCGButtonNumber: 8)
    public static let button10 = MouseButton(uncheckedCGButtonNumber: 9)
    public static let button11 = MouseButton(uncheckedCGButtonNumber: 10)
    public static let button12 = MouseButton(uncheckedCGButtonNumber: 11)

    public static let commonButtons: [MouseButton] = (2...11).map { MouseButton(uncheckedCGButtonNumber: Int64($0)) }

    private init(uncheckedCGButtonNumber: Int64) {
        self.cgButtonNumber = uncheckedCGButtonNumber
    }

    public init?(cgButtonNumber: Int64) {
        guard (Self.minCGButtonNumber...Self.maxCGButtonNumber).contains(cgButtonNumber) else {
            return nil
        }
        self.cgButtonNumber = cgButtonNumber
    }

    public init?(displayNumber: Int) {
        self.init(cgButtonNumber: Int64(displayNumber - 1))
    }

    public static func < (lhs: MouseButton, rhs: MouseButton) -> Bool {
        lhs.cgButtonNumber < rhs.cgButtonNumber
    }

    public var displayName: String {
        switch cgButtonNumber {
        case 2: return "Middle Click (M3)"
        case 3: return "Mouse 4 (Back)"
        case 4: return "Mouse 5 (Forward)"
        default: return "Mouse \(displayNumber) (M\(displayNumber))"
        }
    }

    public var shortName: String {
        "M\(displayNumber)"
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
    case universalBack
    case universalForward
    case browserBack
    case browserForward
    case key(keyCode: UInt16, modifiers: ModifierFlags, label: String)
    case modifierKey(keyCode: UInt16, modifier: ModifierFlags, label: String)

    public var displayName: String {
        switch self {
        case .passThrough:
            return "Pass Through"
        case .universalBack:
            return "Universal Back (Swipe)"
        case .universalForward:
            return "Universal Forward (Swipe)"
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
        case .universalBack:
            return "Swipe ←"
        case .universalForward:
            return "Swipe →"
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

private enum ButtonActionsCodingHelper {
    static func encode(_ buttonActions: [Int64: ButtonAction]) -> [String: ButtonAction] {
        var stringKeyed: [String: ButtonAction] = [:]
        stringKeyed.reserveCapacity(buttonActions.count)
        for (key, value) in buttonActions {
            stringKeyed[String(key)] = value
        }
        return stringKeyed
    }

    static func decode(_ stringKeyed: [String: ButtonAction]) -> [Int64: ButtonAction] {
        var result: [Int64: ButtonAction] = [:]
        result.reserveCapacity(stringKeyed.count)
        for (key, value) in stringKeyed {
            guard let number = Int64(key),
                  MouseButton(cgButtonNumber: number) != nil else { continue }
            result[number] = value
        }
        return result
    }
}

public struct SimpleMapping: Hashable, Codable, Sendable {
    public var buttonActions: [Int64: ButtonAction]

    public var configuredButtons: [MouseButton] {
        buttonActions.keys.sorted().compactMap { MouseButton(cgButtonNumber: $0) }
    }

    public init(buttonActions: [Int64: ButtonAction] = [:]) {
        self.buttonActions = buttonActions
    }

    public init(button4Action: ButtonAction, button5Action: ButtonAction) {
        self.buttonActions = [
            MouseButton.button4.cgButtonNumber: button4Action,
            MouseButton.button5.cgButtonNumber: button5Action
        ]
    }

    private enum CodingKeys: String, CodingKey {
        case buttonActions
        case button4Action
        case button5Action
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let encodedMap = try container.decodeIfPresent([String: ButtonAction].self, forKey: .buttonActions) {
            self.buttonActions = ButtonActionsCodingHelper.decode(encodedMap)
        } else {
            var migrated: [Int64: ButtonAction] = [:]
            if let b4 = try container.decodeIfPresent(ButtonAction.self, forKey: .button4Action) {
                migrated[MouseButton.button4.cgButtonNumber] = b4
            }
            if let b5 = try container.decodeIfPresent(ButtonAction.self, forKey: .button5Action) {
                migrated[MouseButton.button5.cgButtonNumber] = b5
            }
            self.buttonActions = migrated
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(ButtonActionsCodingHelper.encode(buttonActions), forKey: .buttonActions)
    }

    public func action(for button: MouseButton) -> ButtonAction {
        buttonActions[button.cgButtonNumber] ?? .passThrough
    }

    public mutating func setAction(_ action: ButtonAction, for button: MouseButton) {
        buttonActions[button.cgButtonNumber] = action
    }

    public mutating func removeAction(for button: MouseButton) {
        buttonActions.removeValue(forKey: button.cgButtonNumber)
    }
}

public struct AppProfile: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var name: String
    public var matchBundleID: String
    public var matchProcessKeywords: [String]
    public var isEnabled: Bool
    public var buttonActions: [Int64: ButtonAction]

    public var configuredButtons: [MouseButton] {
        buttonActions.keys.sorted().compactMap { MouseButton(cgButtonNumber: $0) }
    }

    public init(
        id: UUID = UUID(),
        name: String,
        matchBundleID: String = "",
        matchProcessKeywords: [String] = [],
        isEnabled: Bool = true,
        buttonActions: [Int64: ButtonAction]
    ) {
        self.id = id
        self.name = name
        self.matchBundleID = matchBundleID
        self.matchProcessKeywords = matchProcessKeywords
        self.isEnabled = isEnabled
        self.buttonActions = buttonActions
    }

    public init(
        id: UUID = UUID(),
        name: String,
        matchBundleID: String = "",
        matchProcessKeywords: [String] = [],
        isEnabled: Bool = true,
        button4Action: ButtonAction,
        button5Action: ButtonAction
    ) {
        self.init(
            id: id,
            name: name,
            matchBundleID: matchBundleID,
            matchProcessKeywords: matchProcessKeywords,
            isEnabled: isEnabled,
            buttonActions: [
                MouseButton.button4.cgButtonNumber: button4Action,
                MouseButton.button5.cgButtonNumber: button5Action
            ]
        )
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case matchBundleID
        case matchProcessKeywords
        case isEnabled
        case buttonActions
        case button4Action
        case button5Action
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        self.matchBundleID = try container.decodeIfPresent(String.self, forKey: .matchBundleID) ?? ""
        self.matchProcessKeywords = try container.decodeIfPresent([String].self, forKey: .matchProcessKeywords) ?? []
        self.isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true

        if let encodedMap = try container.decodeIfPresent([String: ButtonAction].self, forKey: .buttonActions) {
            self.buttonActions = ButtonActionsCodingHelper.decode(encodedMap)
        } else {
            var migrated: [Int64: ButtonAction] = [:]
            if let b4 = try container.decodeIfPresent(ButtonAction.self, forKey: .button4Action) {
                migrated[MouseButton.button4.cgButtonNumber] = b4
            }
            if let b5 = try container.decodeIfPresent(ButtonAction.self, forKey: .button5Action) {
                migrated[MouseButton.button5.cgButtonNumber] = b5
            }
            self.buttonActions = migrated
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(matchBundleID, forKey: .matchBundleID)
        try container.encode(matchProcessKeywords, forKey: .matchProcessKeywords)
        try container.encode(isEnabled, forKey: .isEnabled)
        try container.encode(ButtonActionsCodingHelper.encode(buttonActions), forKey: .buttonActions)
    }

    public func action(for button: MouseButton) -> ButtonAction {
        buttonActions[button.cgButtonNumber] ?? .passThrough
    }

    public mutating func setAction(_ action: ButtonAction, for button: MouseButton) {
        buttonActions[button.cgButtonNumber] = action
    }

    public mutating func removeAction(for button: MouseButton) {
        buttonActions.removeValue(forKey: button.cgButtonNumber)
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
    public static let currentSchemaVersion = 2

    public var schemaVersion: Int
    public var isEnabled: Bool
    public var forceGlobalOverride: Bool
    public var globalOverrideMapping: SimpleMapping
    public var defaultMapping: SimpleMapping
    public var appProfiles: [AppProfile]

    public init(
        schemaVersion: Int = AppConfiguration.currentSchemaVersion,
        isEnabled: Bool = true,
        forceGlobalOverride: Bool = false,
        globalOverrideMapping: SimpleMapping,
        defaultMapping: SimpleMapping,
        appProfiles: [AppProfile]
    ) {
        self.schemaVersion = schemaVersion
        self.isEnabled = isEnabled
        self.forceGlobalOverride = forceGlobalOverride
        self.globalOverrideMapping = globalOverrideMapping
        self.defaultMapping = defaultMapping
        self.appProfiles = appProfiles
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion
        case isEnabled
        case forceGlobalOverride
        case globalOverrideMapping
        case defaultMapping
        case appProfiles
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        self.isEnabled = try container.decode(Bool.self, forKey: .isEnabled)
        self.forceGlobalOverride = try container.decode(Bool.self, forKey: .forceGlobalOverride)
        self.globalOverrideMapping = try container.decode(SimpleMapping.self, forKey: .globalOverrideMapping)
        var decodedDefault = try container.decode(SimpleMapping.self, forKey: .defaultMapping)
        self.appProfiles = try container.decode([AppProfile].self, forKey: .appProfiles)

        if decodedVersion < Self.currentSchemaVersion {
            if decodedDefault.action(for: .button4) == .browserBack {
                decodedDefault.setAction(.universalBack, for: .button4)
            }
            if decodedDefault.action(for: .button5) == .browserForward {
                decodedDefault.setAction(.universalForward, for: .button5)
            }
            self.schemaVersion = Self.currentSchemaVersion
        } else {
            self.schemaVersion = decodedVersion
        }
        self.defaultMapping = decodedDefault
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
            schemaVersion: Self.currentSchemaVersion,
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
                button4Action: .universalBack,
                button5Action: .universalForward
            ),
            appProfiles: [poe2Profile]
        )
    }
}
