import Foundation

public struct ResolvedButtonDecision: Hashable, Sendable {
    public let action: ButtonAction
    public let sourceLabel: String

    public init(action: ButtonAction, sourceLabel: String) {
        self.action = action
        self.sourceLabel = sourceLabel
    }
}

public enum ProfileResolver {
    public static func resolve(
        button: MouseButton,
        config: AppConfiguration,
        frontmostApp: FrontmostAppInfo?
    ) -> ResolvedButtonDecision {
        guard config.isEnabled else {
            return ResolvedButtonDecision(action: .passThrough, sourceLabel: "Paused")
        }

        if config.forceGlobalOverride {
            return ResolvedButtonDecision(
                action: config.globalOverrideMapping.action(for: button),
                sourceLabel: "Global Override"
            )
        }

        if let app = frontmostApp,
           let matchedProfile = config.appProfiles.first(where: { $0.isEnabled && $0.matches(app) }) {
            return ResolvedButtonDecision(
                action: matchedProfile.action(for: button),
                sourceLabel: matchedProfile.name
            )
        }

        return ResolvedButtonDecision(
            action: config.defaultMapping.action(for: button),
            sourceLabel: "Default"
        )
    }

    public static func activeSourceLabel(
        config: AppConfiguration,
        frontmostApp: FrontmostAppInfo?
    ) -> String {
        guard config.isEnabled else {
            return "Paused"
        }
        if config.forceGlobalOverride {
            return "Global Override"
        }
        if let app = frontmostApp,
           let matchedProfile = config.appProfiles.first(where: { $0.isEnabled && $0.matches(app) }) {
            return matchedProfile.name
        }
        return "Default"
    }

    public static func activeMappedButtons(
        config: AppConfiguration,
        frontmostApp: FrontmostAppInfo?
    ) -> [MouseButton] {
        guard config.isEnabled else {
            return []
        }
        if config.forceGlobalOverride {
            return config.globalOverrideMapping.configuredButtons
        }
        if let app = frontmostApp,
           let matchedProfile = config.appProfiles.first(where: { $0.isEnabled && $0.matches(app) }) {
            return matchedProfile.configuredButtons
        }
        return config.defaultMapping.configuredButtons
    }
}
