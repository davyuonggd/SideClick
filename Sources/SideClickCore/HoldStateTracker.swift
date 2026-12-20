import Foundation

public enum SyntheticEvent: Hashable, Sendable {
    case key(keyCode: UInt16, modifiers: ModifierFlags, isDown: Bool)
    case modifier(keyCode: UInt16, modifier: ModifierFlags, isDown: Bool)
}

public struct HoldStateTracker: Sendable {
    private var activeButtons: [Int64: ButtonAction] = [:]

    public init() {}

    public var activeCount: Int {
        activeButtons.count
    }

    public mutating func mouseDown(buttonNumber: Int64, action: ButtonAction) -> SyntheticEvent? {
        if case .passThrough = action {
            return nil
        }
        activeButtons[buttonNumber] = action
        return Self.makeSyntheticEvent(for: action, isDown: true)
    }

    public mutating func mouseUp(buttonNumber: Int64) -> SyntheticEvent? {
        guard let originalAction = activeButtons.removeValue(forKey: buttonNumber) else {
            return nil
        }
        return Self.makeSyntheticEvent(for: originalAction, isDown: false)
    }

    public mutating func releaseAll() -> [SyntheticEvent] {
        let sortedButtons = activeButtons.keys.sorted()
        let events = sortedButtons.compactMap { key -> SyntheticEvent? in
            guard let action = activeButtons[key] else { return nil }
            return Self.makeSyntheticEvent(for: action, isDown: false)
        }
        activeButtons.removeAll()
        return events
    }

    private static func makeSyntheticEvent(for action: ButtonAction, isDown: Bool) -> SyntheticEvent? {
        switch action {
        case .passThrough:
            return nil
        case .browserBack:
            return .key(keyCode: KeyCodeCatalog.leftBracket, modifiers: .command, isDown: isDown)
        case .browserForward:
            return .key(keyCode: KeyCodeCatalog.rightBracket, modifiers: .command, isDown: isDown)
        case let .key(keyCode, modifiers, _):
            return .key(keyCode: keyCode, modifiers: modifiers, isDown: isDown)
        case let .modifierKey(keyCode, modifier, _):
            return .modifier(keyCode: keyCode, modifier: modifier, isDown: isDown)
        }
    }
}
