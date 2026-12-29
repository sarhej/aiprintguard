import Foundation

public struct RulePack: Codable, Sendable, Equatable {
    public var id: String
    public var displayName: String
    public var bundleIdentifiers: [String]
    public var payloadFileNames: [String]
    public var activeLoaderStrings: [String]
    public var leftoverStrings: [String]
    public var capabilitySymbols: [String]
    public var capabilityDylibs: [String]
    public var downloadURL: String
    public var versionPolicy: String

    public init(
        id: String,
        displayName: String,
        bundleIdentifiers: [String],
        payloadFileNames: [String],
        activeLoaderStrings: [String],
        leftoverStrings: [String],
        capabilitySymbols: [String],
        capabilityDylibs: [String],
        downloadURL: String,
        versionPolicy: String
    ) {
        self.id = id
        self.displayName = displayName
        self.bundleIdentifiers = bundleIdentifiers
        self.payloadFileNames = payloadFileNames
        self.activeLoaderStrings = activeLoaderStrings
        self.leftoverStrings = leftoverStrings
        self.capabilitySymbols = capabilitySymbols
        self.capabilityDylibs = capabilityDylibs
        self.downloadURL = downloadURL
        self.versionPolicy = versionPolicy
    }

    public func matches(bundleIdentifier: String) -> Bool {
        bundleIdentifiers.contains(bundleIdentifier)
    }

    public func isPatched(version: String) -> Bool {
        switch versionPolicy {
        case "claude-desktop":
            return ClaudeVersionPolicy.isPatched(version)
        default:
            return false
        }
    }

    public func isAffected(version: String) -> Bool {
        switch versionPolicy {
        case "claude-desktop":
            return ClaudeVersionPolicy.isAffected(version)
        default:
            return AppVersion(raw: version) != nil
        }
    }
}

public enum RulePackLoader {
    public static func loadBundled() throws -> [RulePack] {
        let bundle = Bundle.module
        guard let rulesURL = bundle.url(forResource: "Rules", withExtension: nil) else {
            throw AIPrintGuardError.io("Bundled rule packs are missing.")
        }
        return try load(from: rulesURL)
    }

    public static func load(from directory: URL) throws -> [RulePack] {
        let files = try FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        )
        .filter { $0.pathExtension == "json" }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }

        let decoder = JSONDecoder()
        return try files.map { url in
            let data = try Data(contentsOf: url)
            return try decoder.decode(RulePack.self, from: data)
        }
    }
}
