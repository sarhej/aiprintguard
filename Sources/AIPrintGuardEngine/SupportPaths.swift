import Foundation

public enum SupportPaths {
    public static var applicationSupport: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return support.appendingPathComponent("AIPrintGuard", isDirectory: true)
    }
}
