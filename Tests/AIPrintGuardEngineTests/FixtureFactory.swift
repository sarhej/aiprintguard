import Foundation
@testable import AIPrintGuardEngine

enum FixtureFactory {
    static func makeRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("aiprintguard-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    static func makeApp(
        in directory: URL,
        name: String,
        bundleIdentifier: String,
        version: String,
        asarFiles: [String: Data] = [:],
        extraFiles: [String: Data] = [:],
        corruptASAR: Bool = false
    ) throws -> URL {
        let app = directory.appendingPathComponent("\(name).app", isDirectory: true)
        let contents = app.appendingPathComponent("Contents", isDirectory: true)
        let macos = contents.appendingPathComponent("MacOS", isDirectory: true)
        let resources = contents.appendingPathComponent("Resources", isDirectory: true)
        try FileManager.default.createDirectory(at: macos, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)

        let plist: [String: Any] = [
            "CFBundleIdentifier": bundleIdentifier,
            "CFBundleName": name,
            "CFBundleShortVersionString": version,
            "CFBundleVersion": version,
            "CFBundleExecutable": name,
            "CFBundlePackageType": "APPL"
        ]
        let plistData = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try plistData.write(to: contents.appendingPathComponent("Info.plist"))
        try compilePlainBinary(to: macos.appendingPathComponent(name))

        if corruptASAR {
            try Data("not-an-asar".utf8).write(to: resources.appendingPathComponent("app.asar"))
        } else if !asarFiles.isEmpty {
            try ASARWriter.write(files: asarFiles, to: resources.appendingPathComponent("app.asar"))
        }

        for (relative, data) in extraFiles {
            let url = app.appendingPathComponent(relative)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url)
        }
        return app
    }

    static func compilePlainBinary(to url: URL) throws {
        try compileC(
            source: """
            int main(void) { return 0; }
            """,
            to: url,
            frameworks: []
        )
    }

    static func compileFingerprintBinary(to url: URL) throws {
        try compileC(
            source: """
            #include <sys/sysctl.h>
            #include <CoreGraphics/CoreGraphics.h>
            #include <IOKit/IOKitLib.h>
            int main(void) {
                char buf[32];
                size_t size = sizeof(buf);
                sysctlbyname("hw.model", buf, &size, 0, 0);
                CGEventSourceCounterForEventType(kCGEventSourceStateHIDSystemState, kCGEventKeyDown);
                io_service_t service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"));
                if (service) {
                    CFTypeRef value = IORegistryEntryCreateCFProperty(service, CFSTR("IOPlatformUUID"), kCFAllocatorDefault, 0);
                    if (value) CFRelease(value);
                    IOObjectRelease(service);
                }
                return buf[0] == 0 ? 1 : 0;
            }
            """,
            to: url,
            frameworks: ["CoreGraphics", "IOKit", "CoreFoundation"]
        )
    }

    static func compileC(source: String, to url: URL, frameworks: [String]) throws {
        let src = url.deletingLastPathComponent().appendingPathComponent("\(url.lastPathComponent).c")
        try source.write(to: src, atomically: true, encoding: .utf8)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/clang")
        var args = ["-o", url.path, src.path]
        for framework in frameworks {
            args.append(contentsOf: ["-framework", framework])
        }
        process.arguments = args
        let err = Pipe()
        process.standardError = err
        try process.run()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            let message = String(data: err.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? "clang failed"
            throw AIPrintGuardError.io(message)
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    }

    static func sign(_ app: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        process.arguments = ["-s", "-", "--force", "--deep", app.path]
        try process.run()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            throw AIPrintGuardError.io("codesign failed for \(app.path)")
        }
    }

    static func claudePack() -> RulePack {
        RulePack(
            id: "claude-desktop",
            displayName: "Claude Desktop",
            bundleIdentifiers: ["com.anthropic.claudefordesktop"],
            payloadFileNames: ["umber-finch.bin"],
            activeLoaderStrings: ["sendUmberFinch", "umberFinch", "umber-finch", "umberFinchAsk"],
            leftoverStrings: ["device_check_token", "device_check_unavailable"],
            capabilitySymbols: ["_sysctlbyname", "_CGEventSourceCounterForEventType", "_IORegistryEntryCreateCFProperty"],
            capabilityDylibs: ["IOKit"],
            downloadURL: "https://claude.ai/download",
            versionPolicy: "claude-desktop"
        )
    }
}
