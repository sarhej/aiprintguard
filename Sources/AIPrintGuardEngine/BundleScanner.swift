import Foundation

public struct BundleScanResult: Sendable {
    public var identity: AppIdentity
    public var pack: RulePack?
    public var evidence: [Evidence]
    public var scanError: String?
}

public struct BundleScanner: Sendable {
    public var packs: [RulePack]

    public init(packs: [RulePack]) {
        self.packs = packs
    }

    public func scan(appURL: URL, identity: AppIdentity) -> BundleScanResult {
        let pack = packs.first { $0.matches(bundleIdentifier: identity.bundleIdentifier) }
        var evidence: [Evidence] = []
        var scanError: String?

        if !identity.signatureValid {
            evidence.append(
                Evidence(
                    kind: "signature",
                    title: "Code signature \(identity.signatureStatus)",
                    detail: identity.signer ?? "No signer"
                )
            )
        }

        do {
            try assertBundleReadable(appURL)
            try collectPayloads(appURL: appURL, packs: pack.map { [$0] } ?? packs, into: &evidence)
            try collectStrings(appURL: appURL, pack: pack, scanError: &scanError, into: &evidence)
            if pack != nil {
                try collectCapabilities(appURL: appURL, pack: pack!, into: &evidence)
            }
        } catch {
            if isPermissionError(error) {
                scanError = error.localizedDescription
                evidence.append(
                    Evidence(
                        kind: "permission",
                        title: "App contents could not be read",
                        detail: error.localizedDescription,
                        path: appURL.path
                    )
                )
            } else if pack != nil {
                scanError = error.localizedDescription
            }
        }

        return BundleScanResult(identity: identity, pack: pack, evidence: evidence, scanError: scanError)
    }

    private func collectPayloads(appURL: URL, packs: [RulePack], into evidence: inout [Evidence]) throws {
        let names = Set(packs.flatMap(\.payloadFileNames))
        guard !names.isEmpty else { return }
        let enumerator = FileManager.default.enumerator(
            at: appURL,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        )
        while let item = enumerator?.nextObject() as? URL {
            guard names.contains(item.lastPathComponent) else { continue }
            guard isRegularFile(item) else { continue }
            let hash = try Hashing.sha256Hex(ofFile: item)
            evidence.append(
                Evidence(
                    kind: "payload",
                    title: "Scanner payload \(item.lastPathComponent)",
                    detail: "Found a known device-scan payload.",
                    path: item.path,
                    sha256: hash
                )
            )
        }
    }

    private func collectStrings(
        appURL: URL,
        pack: RulePack?,
        scanError: inout String?,
        into evidence: inout [Evidence]
    ) throws {
        let active = pack?.activeLoaderStrings ?? packs.flatMap(\.activeLoaderStrings)
        let leftover = pack?.leftoverStrings ?? packs.flatMap(\.leftoverStrings)
        let needles = Array(Set(active + leftover))
        guard !needles.isEmpty else { return }

        let files = searchableFiles(in: appURL)
        var foundActive: [String: String] = [:]
        var foundLeftover: [String: String] = [:]

        var asarErrors: [String] = []
        for file in files {
            if file.pathExtension == "asar" {
                do {
                    _ = try ASARArchive.open(file)
                } catch {
                    asarErrors.append("Corrupt ASAR \(file.lastPathComponent): \(error.localizedDescription)")
                }
            }
            let hits: Set<String>
            do {
                hits = try ByteSearch.findNeedles(needles, inFile: file)
            } catch {
                if file.pathExtension == "asar" || isPermissionError(error) {
                    throw error
                }
                continue
            }
            for needle in hits {
                if active.contains(needle) {
                    foundActive[needle] = file.path
                } else {
                    foundLeftover[needle] = file.path
                }
            }
        }
        if !asarErrors.isEmpty {
            let message = asarErrors.joined(separator: "; ")
            if scanError == nil {
                scanError = message
            } else {
                scanError? += "; \(message)"
            }
        }

        for (needle, path) in foundActive.sorted(by: { $0.key < $1.key }) {
            evidence.append(
                Evidence(
                    kind: "loader",
                    title: "Active loader string \(needle)",
                    detail: "Found in \(URL(fileURLWithPath: path).lastPathComponent)",
                    path: path
                )
            )
        }
        for (needle, path) in foundLeftover.sorted(by: { $0.key < $1.key }) {
            evidence.append(
                Evidence(
                    kind: "leftover",
                    title: "Leftover string \(needle)",
                    detail: "Found in \(URL(fileURLWithPath: path).lastPathComponent)",
                    path: path
                )
            )
        }
    }

    private func collectCapabilities(appURL: URL, pack: RulePack, into evidence: inout [Evidence]) throws {
        let binaries = nativeBinaries(in: appURL)
        var hits: Set<String> = []
        var paths: [String] = []
        for binary in binaries {
            do {
                let inspection = try MachOInspector.inspect(binary)
                let found = MachOInspector.fingerprintCapabilities(in: inspection, pack: pack)
                if !found.isEmpty {
                    hits.formUnion(found)
                    paths.append(binary.path)
                }
            } catch {
                continue
            }
        }
        if !hits.isEmpty {
            evidence.append(
                Evidence(
                    kind: "capability",
                    title: "Native fingerprinting capability",
                    detail: hits.sorted().joined(separator: ", "),
                    path: paths.first
                )
            )
        }
    }

    private func assertBundleReadable(_ appURL: URL) throws {
        let contents = appURL.appendingPathComponent("Contents", isDirectory: true)
        if FileManager.default.fileExists(atPath: contents.path) {
            _ = try FileManager.default.contentsOfDirectory(at: contents, includingPropertiesForKeys: nil)
            let resources = contents.appendingPathComponent("Resources", isDirectory: true)
            if FileManager.default.fileExists(atPath: resources.path) {
                _ = try FileManager.default.contentsOfDirectory(at: resources, includingPropertiesForKeys: nil)
            }
            return
        }
        _ = try FileManager.default.contentsOfDirectory(at: appURL, includingPropertiesForKeys: nil)
    }

    private func searchableFiles(in appURL: URL) -> [URL] {
        var files: [URL] = []
        let enumerator = FileManager.default.enumerator(
            at: appURL,
            includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]
        )
        while let item = enumerator?.nextObject() as? URL {
            guard isRegularFile(item) else { continue }
            if item.path.contains("/node_modules/") { continue }
            let ext = item.pathExtension.lowercased()
            if ["asar", "js", "mjs", "cjs"].contains(ext) {
                files.append(item)
            }
        }
        return files
    }

    private func nativeBinaries(in appURL: URL) -> [URL] {
        var files: [URL] = []
        let enumerator = FileManager.default.enumerator(
            at: appURL,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        )
        while let item = enumerator?.nextObject() as? URL {
            guard isRegularFile(item) else { continue }
            let ext = item.pathExtension.lowercased()
            if ext == "node" || item.path.contains("/Contents/MacOS/") {
                files.append(item)
            }
        }
        return files
    }

    private func isRegularFile(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) ?? false
    }

    private func isPermissionError(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain && (
            nsError.code == NSFileReadNoPermissionError || nsError.code == NSFileReadUnknownError
        ) {
            return true
        }
        if nsError.domain == NSPOSIXErrorDomain && (nsError.code == Int(EACCES) || nsError.code == Int(EPERM)) {
            return true
        }
        return nsError.localizedDescription.localizedCaseInsensitiveContains("permission")
    }
}
