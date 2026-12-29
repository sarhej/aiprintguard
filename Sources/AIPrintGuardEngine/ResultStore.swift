import Foundation

public struct ResultStore: Sendable {
    public var directory: URL

    public init(directory: URL? = nil) {
        if let directory {
            self.directory = directory
        } else {
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
            self.directory = support.appendingPathComponent("AIPrintGuard", isDirectory: true)
        }
    }

    public var lastScanURL: URL {
        directory.appendingPathComponent("last-scan.json")
    }

    public func save(_ report: ScanReport) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(report)
        guard !Self.containsSensitiveMaterial(data) else {
            throw AIPrintGuardError.io("Refusing to persist scan results that match sensitive material filters.")
        }
        try data.write(to: lastScanURL, options: .atomic)
    }

    public func load() throws -> ScanReport? {
        guard FileManager.default.fileExists(atPath: lastScanURL.path) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(ScanReport.self, from: Data(contentsOf: lastScanURL))
    }

    public static func containsSensitiveMaterial(_ data: Data) -> Bool {
        let text = String(decoding: data, as: UTF8.self).lowercased()
        let banned = ["sessionkey", "authorization:", "bearer ", "chat_content", "\"messages\""]
        return banned.contains { text.contains($0) }
    }
}
