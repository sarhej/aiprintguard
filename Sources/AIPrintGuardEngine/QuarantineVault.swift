import Foundation

public struct QuarantineVault: Sendable {
    public var root: URL

    public init(root: URL? = nil) {
        if let root {
            self.root = root
        } else {
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
            self.root = support.appendingPathComponent("AIPrintGuard/Quarantine", isDirectory: true)
        }
    }

    public func records() throws -> [QuarantineRecord] {
        let index = root.appendingPathComponent("index.json")
        guard FileManager.default.fileExists(atPath: index.path) else { return [] }
        let data = try Data(contentsOf: index)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([QuarantineRecord].self, from: data)
    }

    @discardableResult
    public func quarantine(
        file: URL,
        confirmed: Bool,
        owningApp: URL?,
        expectedSHA256: String? = nil
    ) throws -> QuarantineRecord {
        guard confirmed else {
            throw AIPrintGuardError.confirmationRequired
        }
        guard FileManager.default.fileExists(atPath: file.path) else {
            throw AIPrintGuardError.fileMissing(file.path)
        }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let hash = try SecureFileIO.sha256Hex(ofRegularFile: file)
        if let expectedSHA256, expectedSHA256 != hash {
            throw AIPrintGuardError.hashMismatch
        }
        let id = UUID().uuidString
        let vaultFile = root.appendingPathComponent("\(id)-\(file.lastPathComponent)")
        let copiedHash = try SecureFileIO.copyRegularFile(from: file, to: vaultFile)
        guard copiedHash == hash else {
            try? FileManager.default.removeItem(at: vaultFile)
            throw AIPrintGuardError.hashMismatch
        }
        let vaultVerify = try SecureFileIO.sha256Hex(ofRegularFile: vaultFile)
        guard vaultVerify == hash else {
            try? FileManager.default.removeItem(at: vaultFile)
            throw AIPrintGuardError.hashMismatch
        }

        var record = QuarantineRecord(
            id: id,
            originalPath: file.path,
            vaultPath: vaultFile.path,
            sha256: hash,
            signatureInvalidAfterQuarantine: false
        )
        var all = try records()
        all.append(record)
        do {
            try write(all)
        } catch {
            try? FileManager.default.removeItem(at: vaultFile)
            throw error
        }
        do {
            try SecureFileIO.removeRegularFile(at: file)
        } catch {
            var rollback = all
            rollback.removeAll { $0.id == id }
            try? write(rollback)
            try? FileManager.default.removeItem(at: vaultFile)
            throw error
        }
        if let owningApp {
            let signature = CodeSignatureInspector.inspect(appURL: owningApp)
            record.signatureInvalidAfterQuarantine = !signature.valid
            if record.signatureInvalidAfterQuarantine {
                all[all.count - 1] = record
                try write(all)
            }
        }
        return record
    }

    public func restore(id: String) throws {
        var all = try records()
        guard let index = all.firstIndex(where: { $0.id == id }) else {
            throw AIPrintGuardError.vaultRecordMissing(id)
        }
        let record = all[index]
        let vaultFile = URL(fileURLWithPath: record.vaultPath)
        guard FileManager.default.fileExists(atPath: vaultFile.path) else {
            throw AIPrintGuardError.fileMissing(record.vaultPath)
        }
        let hash = try SecureFileIO.sha256Hex(ofRegularFile: vaultFile)
        guard hash == record.sha256 else {
            throw AIPrintGuardError.hashMismatch
        }
        let original = URL(fileURLWithPath: record.originalPath)
        try FileManager.default.createDirectory(at: original.deletingLastPathComponent(), withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: original.path) {
            if (try? SecureFileIO.assertRegularFile(at: original)) != nil {
                try SecureFileIO.removeRegularFile(at: original)
            } else {
                try FileManager.default.removeItem(at: original)
            }
        }
        _ = try SecureFileIO.copyRegularFile(from: vaultFile, to: original)
        let restoredHash = try SecureFileIO.sha256Hex(ofRegularFile: original)
        guard restoredHash == record.sha256 else {
            try? FileManager.default.removeItem(at: original)
            throw AIPrintGuardError.hashMismatch
        }
        try SecureFileIO.removeRegularFile(at: vaultFile)
        all.remove(at: index)
        try write(all)
    }

    private func write(_ records: [QuarantineRecord]) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(records)
        try data.write(to: root.appendingPathComponent("index.json"), options: .atomic)
    }
}
