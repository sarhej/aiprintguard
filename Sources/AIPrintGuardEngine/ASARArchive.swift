import Foundation

public struct ASARFileEntry: Sendable, Equatable {
    public var path: String
    public var size: Int
    public var offset: Int
}

public struct ASARArchive: Sendable {
    public static let maxJSONIndexBytes = 32 * 1024 * 1024
    private static let maxFlattenDepth = 64
    private static let maxFlattenEntries = 100_000

    public let url: URL
    public let files: [ASARFileEntry]
    public let contentOffset: Int

    public static func open(_ url: URL) throws -> ASARArchive {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        guard let prefix = try handle.read(upToCount: 16), prefix.count == 16 else {
            throw AIPrintGuardError.io("ASAR header is truncated: \(url.path)")
        }
        let sizePickle = prefix.readUInt32LE(at: 0)
        let headerPickleSize = Int(prefix.readUInt32LE(at: 4))
        let headerPayloadSize = Int(prefix.readUInt32LE(at: 8))
        let jsonSize = Int(prefix.readUInt32LE(at: 12))
        guard sizePickle == 4,
              headerPickleSize > 8,
              jsonSize > 0,
              jsonSize <= maxJSONIndexBytes,
              headerPayloadSize >= jsonSize else {
            throw AIPrintGuardError.io("ASAR header is invalid: \(url.path)")
        }
        guard let jsonData = try handle.read(upToCount: jsonSize), jsonData.count == jsonSize else {
            throw AIPrintGuardError.io("ASAR index is truncated: \(url.path)")
        }
        let object = try JSONSerialization.jsonObject(with: jsonData)
        guard let root = object as? [String: Any], let files = root["files"] as? [String: Any] else {
            throw AIPrintGuardError.io("ASAR index is not a file map: \(url.path)")
        }
        var entries: [ASARFileEntry] = []
        flatten(files, prefix: "", depth: 0, into: &entries)
        let contentOffset = 8 + headerPickleSize
        return ASARArchive(url: url, files: entries, contentOffset: contentOffset)
    }

    public func contains(_ needle: String) throws -> Bool {
        try ByteSearch.contains(needle, inFile: url)
    }

    private static func flatten(
        _ node: [String: Any],
        prefix: String,
        depth: Int,
        into entries: inout [ASARFileEntry]
    ) {
        guard depth < maxFlattenDepth, entries.count < maxFlattenEntries else { return }
        for (name, value) in node {
            let path = prefix.isEmpty ? name : "\(prefix)/\(name)"
            guard let dict = value as? [String: Any] else { continue }
            if let children = dict["files"] as? [String: Any] {
                flatten(children, prefix: path, depth: depth + 1, into: &entries)
                continue
            }
            let size = dict["size"] as? Int ?? 0
            let offset: Int
            if let offsetString = dict["offset"] as? String, let parsed = Int(offsetString) {
                offset = parsed
            } else if let offsetNumber = dict["offset"] as? Int {
                offset = offsetNumber
            } else {
                continue
            }
            entries.append(ASARFileEntry(path: path, size: size, offset: offset))
        }
    }
}

public enum ASARWriter {
    public static func write(files: [String: Data], to url: URL) throws {
        var index: [String: Any] = [:]
        var blobs = Data()
        for name in files.keys.sorted() {
            let data = files[name] ?? Data()
            insert(path: name.split(separator: "/").map(String.init), data: data, offset: blobs.count, into: &index)
            blobs.append(data)
        }
        let root: [String: Any] = ["files": index]
        let json = try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])
        var headerPickle = Data()
        headerPickle.appendUInt32LE(UInt32(4 + json.count))
        headerPickle.appendUInt32LE(UInt32(json.count))
        headerPickle.append(json)
        while headerPickle.count % 4 != 0 {
            headerPickle.append(0)
        }
        var output = Data()
        output.appendUInt32LE(4)
        output.appendUInt32LE(UInt32(headerPickle.count))
        output.append(headerPickle)
        output.append(blobs)
        try output.write(to: url)
    }

    private static func insert(path: [String], data: Data, offset: Int, into node: inout [String: Any]) {
        guard let first = path.first else { return }
        if path.count == 1 {
            node[first] = [
                "size": data.count,
                "offset": String(offset)
            ]
            return
        }
        var child = node[first] as? [String: Any] ?? ["files": [String: Any]()]
        var files = child["files"] as? [String: Any] ?? [:]
        insert(path: Array(path.dropFirst()), data: data, offset: offset, into: &files)
        child["files"] = files
        node[first] = child
    }
}

private extension Data {
    func readUInt32LE(at offset: Int) -> UInt32 {
        UInt32(self[offset])
            | UInt32(self[offset + 1]) << 8
            | UInt32(self[offset + 2]) << 16
            | UInt32(self[offset + 3]) << 24
    }

    mutating func appendUInt32LE(_ value: UInt32) {
        var little = value.littleEndian
        Swift.withUnsafeBytes(of: &little) { append(contentsOf: $0) }
    }
}
