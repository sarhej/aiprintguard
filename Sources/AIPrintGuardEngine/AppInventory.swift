import Foundation

public struct AppInventory: Sendable {
    public var directories: [URL]

    public init(directories: [URL]? = nil) {
        if let directories {
            self.directories = directories
        } else {
            var defaults = [URL(fileURLWithPath: "/Applications", isDirectory: true)]
            let homeApps = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)
            defaults.append(homeApps)
            self.directories = defaults
        }
    }

    public func discover() -> [URL] {
        var found: [URL] = []
        let fileManager = FileManager.default
        for directory in directories {
            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: directory.path, isDirectory: &isDirectory), isDirectory.boolValue else {
                continue
            }
            let children: [URL]
            do {
                children = try fileManager.contentsOfDirectory(
                    at: directory,
                    includingPropertiesForKeys: [.isDirectoryKey],
                    options: [.skipsHiddenFiles]
                )
            } catch {
                continue
            }
            for child in children where child.pathExtension == "app" {
                found.append(child)
            }
        }
        return found.sorted { $0.path < $1.path }
    }

    public func identity(for appURL: URL) -> AppIdentity {
        let info = readInfoPlist(appURL)
        let signature = CodeSignatureInspector.inspect(appURL: appURL)
        let bundleIdentifier = info["CFBundleIdentifier"] as? String ?? ""
        let name = (info["CFBundleName"] as? String)
            ?? (info["CFBundleDisplayName"] as? String)
            ?? appURL.deletingPathExtension().lastPathComponent
        let version = (info["CFBundleShortVersionString"] as? String)
            ?? (info["CFBundleVersion"] as? String)
            ?? ""
        return AppIdentity(
            path: appURL.path,
            bundleIdentifier: bundleIdentifier,
            name: name,
            version: version,
            signer: signature.signer,
            signatureValid: signature.valid,
            signatureStatus: signature.status
        )
    }

    private func readInfoPlist(_ appURL: URL) -> [String: Any] {
        let plistURL = appURL.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: plistURL),
              let object = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let dictionary = object as? [String: Any] else {
            return [:]
        }
        return dictionary
    }
}
