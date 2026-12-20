import Foundation

public final class ConfigStore: Sendable {
    public let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    public static func defaultConfigURL() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        return appSupport
            .appendingPathComponent("SideClick", isDirectory: true)
            .appendingPathComponent("config.json", isDirectory: false)
    }

    public convenience init() {
        self.init(fileURL: Self.defaultConfigURL())
    }

    public func load() -> AppConfiguration {
        let fileManager = FileManager.default
        if !fileManager.fileExists(atPath: fileURL.path) {
            let defaults = AppConfiguration.makeDefault()
            try? save(defaults)
            return defaults
        }

        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            return try decoder.decode(AppConfiguration.self, from: data)
        } catch {
            return AppConfiguration.makeDefault()
        }
    }

    public func save(_ config: AppConfiguration) throws {
        let directoryURL = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(config)
        try data.write(to: fileURL, options: .atomic)
    }
}
