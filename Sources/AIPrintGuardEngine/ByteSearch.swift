import Foundation

public enum ByteSearch {
    public static func contains(_ needle: String, inFile url: URL) throws -> Bool {
        try !findNeedles([needle], inFile: url).isEmpty
    }

    public static func findNeedles(_ needles: [String], inFile url: URL) throws -> Set<String> {
        let encoded: [(String, Data)] = needles.compactMap { needle in
            guard let data = needle.data(using: .utf8), !data.isEmpty else { return nil }
            return (needle, data)
        }
        guard !encoded.isEmpty else { return [] }

        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let overlap = max((encoded.map(\.1.count).max() ?? 1) - 1, 0)
        var window = Data()
        var found: Set<String> = []

        while found.count < encoded.count {
            let chunk = try handle.read(upToCount: 1024 * 1024) ?? Data()
            if chunk.isEmpty {
                for (needle, data) in encoded where window.range(of: data) != nil {
                    found.insert(needle)
                }
                return found
            }
            window.append(chunk)
            for (needle, data) in encoded where !found.contains(needle) && window.range(of: data) != nil {
                found.insert(needle)
            }
            if window.count > overlap {
                window.removeFirst(window.count - overlap)
            }
        }
        return found
    }
}
