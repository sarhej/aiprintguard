import Foundation

public struct AppVersion: Equatable, Comparable, Sendable {
    public let parts: [Int]
    public let raw: String

    public init?(raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let tokens = trimmed.split(separator: ".", omittingEmptySubsequences: false)
        guard !tokens.isEmpty else { return nil }
        var parsed: [Int] = []
        for token in tokens {
            guard !token.isEmpty, token.allSatisfy(\.isNumber), let value = Int(token) else {
                return nil
            }
            parsed.append(value)
        }
        self.parts = parsed
        self.raw = trimmed
    }

    public init(_ parts: Int...) {
        self.parts = parts
        self.raw = parts.map(String.init).joined(separator: ".")
    }

    public static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        let count = max(lhs.parts.count, rhs.parts.count)
        for index in 0..<count {
            let left = index < lhs.parts.count ? lhs.parts[index] : 0
            let right = index < rhs.parts.count ? rhs.parts[index] : 0
            if left != right {
                return left < right
            }
        }
        return false
    }
}

public enum ClaudeVersionPolicy {
    public static let patchedStable = AppVersion(20, 3155, 2)
    public static let patchedLatest = AppVersion(20, 9373, 0)
    public static let patchedStaggered = AppVersion(19, 39161, 8)
    public static let nextMajor = AppVersion(20, 0, 0)

    public static func parse(_ raw: String) -> AppVersion? {
        AppVersion(raw: raw)
    }

    public static func isPatched(_ raw: String) -> Bool {
        guard let version = parse(raw) else { return false }
        if version >= patchedStable {
            return true
        }
        if version >= patchedStaggered && version < nextMajor {
            return true
        }
        return false
    }

    public static func isAffected(_ raw: String) -> Bool {
        parse(raw) != nil && !isPatched(raw)
    }
}
