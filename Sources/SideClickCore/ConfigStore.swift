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
            let loaded = try decoder.decode(AppConfiguration.self, from: data)
            if Self.needsSchemaMigrationPersistence(rawData: data, targetVersion: AppConfiguration.currentSchemaVersion) {
                try? save(loaded)
            }
            return loaded
        } catch {
            return AppConfiguration.makeDefault()
        }
    }

    private static func needsSchemaMigrationPersistence(rawData: Data, targetVersion: Int) -> Bool {
        guard let object = try? JSONSerialization.jsonObject(with: rawData) as? [String: Any],
              let version = object["schemaVersion"] as? Int else {
            return true
        }
        return version < targetVersion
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
