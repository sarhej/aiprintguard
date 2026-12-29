import Foundation
import XCTest
@testable import AIPrintGuardEngine

final class AIPrintGuardEngineTests: XCTestCase {
    func testT01DiscoversApplicationsBundles() throws {
        let inventory = AppInventory()
        let found = inventory.discover()
        XCTAssertTrue(found.contains(URL(fileURLWithPath: "/Applications/Claude.app")) || !FileManager.default.fileExists(atPath: "/Applications/Claude.app"))
        XCTAssertFalse(found.contains(where: { $0.path.contains(".app/") }))
    }

    func testT02ReadsIdentity() throws {
        let identity = AppInventory().identity(for: URL(fileURLWithPath: "/Applications/Claude.app"))
        XCTAssertEqual(identity.bundleIdentifier, "com.anthropic.claudefordesktop")
        XCTAssertFalse(identity.version.isEmpty)
        XCTAssertEqual(identity.path, "/Applications/Claude.app")
        XCTAssertNotNil(identity.signer)
    }

    func testT03IgnoresNonAppsAndNestedHelpers() throws {
        let root = try FixtureFactory.makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try Data("nope".utf8).write(to: root.appendingPathComponent("notes.txt"))
        let app = try FixtureFactory.makeApp(
            in: root,
            name: "Claude",
            bundleIdentifier: "com.anthropic.claudefordesktop",
            version: "20.3155.2"
        )
        let helper = app.appendingPathComponent("Contents/Frameworks/Claude Helper.app")
        try FileManager.default.createDirectory(at: helper, withIntermediateDirectories: true)
        let found = AppInventory(directories: [root]).discover()
        XCTAssertEqual(found.map(\.lastPathComponent), ["Claude.app"])
    }

    func testT04MissingApplicationsFolder() {
        let missing = URL(fileURLWithPath: "/tmp/aiprintguard-missing-\(UUID().uuidString)")
        let found = AppInventory(directories: [missing]).discover()
        XCTAssertEqual(found, [])
    }

    func testT05StableBelowPatched() {
        XCTAssertTrue(ClaudeVersionPolicy.parse("20.3155.1")! < ClaudeVersionPolicy.patchedStable)
        XCTAssertFalse(ClaudeVersionPolicy.isPatched("20.3155.1"))
    }

    func testT06PatchedStable() {
        XCTAssertTrue(ClaudeVersionPolicy.isPatched("20.3155.2"))
    }

    func testT07PatchedLatest() {
        XCTAssertTrue(ClaudeVersionPolicy.isPatched("20.9373.0"))
        XCTAssertTrue(ClaudeVersionPolicy.parse("20.9373.0")! >= ClaudeVersionPolicy.patchedLatest)
    }

    func testT08PatchedStaggered() {
        XCTAssertTrue(ClaudeVersionPolicy.isPatched("19.39161.8"))
    }

    func testT09BelowPatchedStaggered() {
        XCTAssertFalse(ClaudeVersionPolicy.isPatched("19.39161.7"))
        XCTAssertTrue(ClaudeVersionPolicy.isAffected("19.39161.7"))
    }

    func testT10MalformedVersions() {
        XCTAssertNil(ClaudeVersionPolicy.parse("20.3155.x"))
        XCTAssertNil(ClaudeVersionPolicy.parse(""))
        XCTAssertFalse(ClaudeVersionPolicy.isPatched("not-a-version"))
        XCTAssertFalse(ClaudeVersionPolicy.isAffected("not-a-version"))
    }

    func testT11FindsPayloadAndHash() throws {
        let root = try FixtureFactory.makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let payload = Data("fingerprint-payload".utf8)
        let app = try FixtureFactory.makeApp(
            in: root,
            name: "Claude",
            bundleIdentifier: "com.anthropic.claudefordesktop",
            version: "20.3155.1",
            extraFiles: ["Contents/Resources/umber-finch.bin": payload]
        )
        let identity = AppInventory(directories: [root]).identity(for: app)
        let result = BundleScanner(packs: [FixtureFactory.claudePack()]).scan(appURL: app, identity: identity)
        let evidence = try XCTUnwrap(result.evidence.first { $0.kind == "payload" })
        XCTAssertEqual(evidence.sha256, Hashing.sha256Hex(of: payload))
    }

    func testT12FindsLoaderStringsInASAR() throws {
        let root = try FixtureFactory.makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let app = try FixtureFactory.makeApp(
            in: root,
            name: "Claude",
            bundleIdentifier: "com.anthropic.claudefordesktop",
            version: "20.3155.1",
            asarFiles: [
                "index.js": Data("sendUmberFinch(); umber-finch; device_check_token".utf8)
            ]
        )
        let identity = AppInventory(directories: [root]).identity(for: app)
        let result = BundleScanner(packs: [FixtureFactory.claudePack()]).scan(appURL: app, identity: identity)
        let titles = result.evidence.map(\.title).joined(separator: " ")
        XCTAssertTrue(titles.contains("sendUmberFinch"))
        XCTAssertTrue(titles.contains("umber-finch"))
        XCTAssertTrue(titles.contains("device_check_token"))
    }

    func testT13LeftoverUnavailableIsInfo() throws {
        let finding = try scoreFixture(version: "20.3155.2", asar: "device_check_unavailable")
        XCTAssertEqual(finding.severity, .info)
    }

    func testT14PatchedLeftoverNoPayloadIsInfo() throws {
        let finding = try scoreFixture(version: "20.3155.2", asar: "device_check_token device_check_unavailable")
        XCTAssertEqual(finding.severity, .info)
        XCTAssertFalse(finding.evidence.contains { $0.kind == "payload" })
    }

    func testT15AffectedPlusLoaderIsCritical() throws {
        let finding = try scoreFixture(version: "20.3155.1", asar: "sendUmberFinch umber-finch")
        XCTAssertEqual(finding.severity, .critical)
    }

    func testT16PatchedMissingPayloadIsNotCritical() throws {
        let finding = try scoreFixture(version: "20.3155.2", asar: "console.log('ok')")
        XCTAssertNotEqual(finding.severity, .critical)
    }

    func testT17CorruptASARDoesNotStopOtherApps() throws {
        let root = try FixtureFactory.makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try FixtureFactory.makeApp(
            in: root,
            name: "Broken",
            bundleIdentifier: "com.anthropic.claudefordesktop",
            version: "20.3155.2",
            corruptASAR: true
        )
        _ = try FixtureFactory.makeApp(
            in: root,
            name: "Good",
            bundleIdentifier: "com.example.good",
            version: "1.0.0",
            asarFiles: ["index.js": Data("ok".utf8)]
        )
        let store = ResultStore(directory: root.appendingPathComponent("support"))
        let coordinator = try ScanCoordinator(
            inventory: AppInventory(directories: [root]),
            packs: [FixtureFactory.claudePack()],
            store: store
        )
        let report = coordinator.scan()
        XCTAssertTrue(report.errors.contains { $0.contains("Broken") })
        XCTAssertTrue(report.findings.contains { $0.identity.name == "Broken" })
    }

    func testT18RecordsFingerprintImports() throws {
        let root = try FixtureFactory.makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let binary = root.appendingPathComponent("fingerprint")
        try FixtureFactory.compileFingerprintBinary(to: binary)
        let inspection = try MachOInspector.inspect(binary)
        let hits = MachOInspector.fingerprintCapabilities(in: inspection, pack: FixtureFactory.claudePack())
        XCTAssertTrue(hits.contains("IOKit") || hits.contains("_IORegistryEntryCreateCFProperty"))
        XCTAssertTrue(hits.contains("_sysctlbyname"))
        XCTAssertTrue(hits.contains("_CGEventSourceCounterForEventType"))
    }

    func testT19CapabilityAloneIsInfo() throws {
        let root = try FixtureFactory.makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let app = try FixtureFactory.makeApp(
            in: root,
            name: "Claude",
            bundleIdentifier: "com.anthropic.claudefordesktop",
            version: "20.3155.2"
        )
        try FixtureFactory.compileFingerprintBinary(to: app.appendingPathComponent("Contents/MacOS/Claude"))
        let identity = AppInventory(directories: [root]).identity(for: app)
        let result = BundleScanner(packs: [FixtureFactory.claudePack()]).scan(appURL: app, identity: identity)
        let finding = try XCTUnwrap(Scorer.score(result))
        XCTAssertEqual(finding.severity, .info)
        XCTAssertTrue(finding.evidence.contains { $0.kind == "capability" })
    }

    func testT20PlainBinaryHasNoCapabilityFinding() throws {
        let root = try FixtureFactory.makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let app = try FixtureFactory.makeApp(
            in: root,
            name: "Claude",
            bundleIdentifier: "com.anthropic.claudefordesktop",
            version: "20.3155.2"
        )
        let identity = AppInventory(directories: [root]).identity(for: app)
        let result = BundleScanner(packs: [FixtureFactory.claudePack()]).scan(appURL: app, identity: identity)
        XCTAssertFalse(result.evidence.contains { $0.kind == "capability" })
    }

    func testT21CriticalRequiresPayloadOrAffectedLoader() throws {
        let payload = try scoreFixture(version: "20.3155.2", extra: ["Contents/Resources/umber-finch.bin": Data("x".utf8)])
        XCTAssertEqual(payload.severity, .critical)
        let loader = try scoreFixture(version: "20.3155.1", asar: "sendUmberFinch")
        XCTAssertEqual(loader.severity, .critical)
        let leftover = try scoreFixture(version: "20.3155.2", asar: "device_check_token")
        XCTAssertNotEqual(leftover.severity, .critical)
    }

    func testT22AffectedWithoutPayloadIsWarning() throws {
        let finding = try scoreFixture(version: "20.3155.1", asar: "console.log('ok')")
        XCTAssertEqual(finding.severity, .warning)
    }

    func testT23PatchedWithoutPayloadOrLoader() throws {
        let finding = try scoreFixture(version: "20.3155.2", asar: "console.log('ok')")
        XCTAssertTrue(finding.severity == .clean || finding.severity == .info)
        XCTAssertNotEqual(finding.severity, .critical)
        XCTAssertNotEqual(finding.severity, .warning)
    }

    func testT24FindingsSortBySeverity() {
        let identity = AppIdentity(path: "/a", bundleIdentifier: "a", name: "A", version: "1", signer: nil, signatureValid: false, signatureStatus: "unsigned")
        let findings = [
            Finding(identity: identity, severity: .clean, summary: "", evidence: []),
            Finding(identity: identity, severity: .critical, summary: "", evidence: []),
            Finding(identity: identity, severity: .info, summary: "", evidence: []),
            Finding(identity: identity, severity: .warning, summary: "", evidence: [])
        ]
        XCTAssertEqual(Scorer.sorted(findings).map(\.severity), [.critical, .warning, .info, .clean])
    }

    func testT25WatcherRescansWhenPayloadAppears() throws {
        let root = try FixtureFactory.makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let app = try FixtureFactory.makeApp(
            in: root,
            name: "Claude",
            bundleIdentifier: "com.anthropic.claudefordesktop",
            version: "20.3155.2",
            asarFiles: ["index.js": Data("ok".utf8)]
        )
        let store = ResultStore(directory: root.appendingPathComponent("support"))
        let coordinator = try ScanCoordinator(
            inventory: AppInventory(directories: [root]),
            packs: [FixtureFactory.claudePack()],
            store: store
        )
        XCTAssertNotEqual(coordinator.scan().findings.first?.severity, .critical)

        let expectation = expectation(description: "watcher")
        let watcher = BundleWatcher(paths: [root.path])
        watcher.onChange = {
            expectation.fulfill()
        }
        watcher.start()
        try Data("payload".utf8).write(to: app.appendingPathComponent("Contents/Resources/umber-finch.bin"))
        wait(for: [expectation], timeout: 5)
        watcher.stop()
        XCTAssertEqual(coordinator.scan().findings.first?.severity, .critical)
    }

    func testT26RemovingPayloadClearsCritical() throws {
        let root = try FixtureFactory.makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let payload = Data("payload".utf8)
        let app = try FixtureFactory.makeApp(
            in: root,
            name: "Claude",
            bundleIdentifier: "com.anthropic.claudefordesktop",
            version: "20.3155.2",
            extraFiles: ["Contents/Resources/umber-finch.bin": payload]
        )
        let coordinator = try ScanCoordinator(
            inventory: AppInventory(directories: [root]),
            packs: [FixtureFactory.claudePack()],
            store: ResultStore(directory: root.appendingPathComponent("support"))
        )
        XCTAssertEqual(coordinator.scan().findings.first?.severity, .critical)
        try FileManager.default.removeItem(at: app.appendingPathComponent("Contents/Resources/umber-finch.bin"))
        XCTAssertNotEqual(coordinator.scan().findings.first?.severity, .critical)
    }

    func testT27ConfirmedQuarantineWritesVaultRecord() throws {
        let root = try FixtureFactory.makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("umber-finch.bin")
        try Data("payload".utf8).write(to: file)
        let vault = QuarantineVault(root: root.appendingPathComponent("vault"))
        let record = try vault.quarantine(file: file, confirmed: true, owningApp: nil)
        XCTAssertEqual(record.originalPath, file.path)
        XCTAssertEqual(record.sha256, Hashing.sha256Hex(of: Data("payload".utf8)))
        XCTAssertTrue(FileManager.default.fileExists(atPath: record.vaultPath))
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testT28QuarantineRequiresConfirmation() throws {
        let root = try FixtureFactory.makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("umber-finch.bin")
        try Data("payload".utf8).write(to: file)
        let vault = QuarantineVault(root: root.appendingPathComponent("vault"))
        XCTAssertThrowsError(try vault.quarantine(file: file, confirmed: false, owningApp: nil)) { error in
            XCTAssertEqual(error as? AIPrintGuardError, .confirmationRequired)
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
    }

    func testT29FindingUpdatesAfterQuarantine() throws {
        let root = try FixtureFactory.makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let app = try FixtureFactory.makeApp(
            in: root,
            name: "Claude",
            bundleIdentifier: "com.anthropic.claudefordesktop",
            version: "20.3155.2",
            extraFiles: ["Contents/Resources/umber-finch.bin": Data("payload".utf8)]
        )
        let coordinator = try ScanCoordinator(
            inventory: AppInventory(directories: [root]),
            packs: [FixtureFactory.claudePack()],
            store: ResultStore(directory: root.appendingPathComponent("support"))
        )
        XCTAssertEqual(coordinator.scan().findings.first?.severity, .critical)
        let vault = QuarantineVault(root: root.appendingPathComponent("vault"))
        try vault.quarantine(
            file: app.appendingPathComponent("Contents/Resources/umber-finch.bin"),
            confirmed: true,
            owningApp: app
        )
        XCTAssertFalse(FileManager.default.fileExists(atPath: app.appendingPathComponent("Contents/Resources/umber-finch.bin").path))
        XCTAssertNotEqual(coordinator.scan().findings.first?.severity, .critical)
    }

    func testT30RestorePutsSameBytesBack() throws {
        let root = try FixtureFactory.makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("umber-finch.bin")
        let bytes = Data("payload-bytes".utf8)
        try bytes.write(to: file)
        let vault = QuarantineVault(root: root.appendingPathComponent("vault"))
        let record = try vault.quarantine(file: file, confirmed: true, owningApp: nil)
        try vault.restore(id: record.id)
        XCTAssertEqual(try Data(contentsOf: file), bytes)
    }

    func testT31RestoreFailsSafely() throws {
        let root = try FixtureFactory.makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let vault = QuarantineVault(root: root.appendingPathComponent("vault"))
        XCTAssertThrowsError(try vault.restore(id: "missing"))

        let file = root.appendingPathComponent("umber-finch.bin")
        try Data("payload".utf8).write(to: file)
        let record = try vault.quarantine(file: file, confirmed: true, owningApp: nil)
        try Data("tampered".utf8).write(to: URL(fileURLWithPath: record.vaultPath))
        XCTAssertThrowsError(try vault.restore(id: record.id)) { error in
            XCTAssertEqual(error as? AIPrintGuardError, .hashMismatch)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testT32QuarantineInvalidatesSignedApp() throws {
        let root = try FixtureFactory.makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let app = try FixtureFactory.makeApp(
            in: root,
            name: "Claude",
            bundleIdentifier: "com.anthropic.claudefordesktop",
            version: "20.3155.2",
            extraFiles: ["Contents/Resources/umber-finch.bin": Data("payload".utf8)]
        )
        try FixtureFactory.sign(app)
        XCTAssertTrue(CodeSignatureInspector.inspect(appURL: app).valid)
        let vault = QuarantineVault(root: root.appendingPathComponent("vault"))
        let record = try vault.quarantine(
            file: app.appendingPathComponent("Contents/Resources/umber-finch.bin"),
            confirmed: true,
            owningApp: app
        )
        XCTAssertTrue(record.signatureInvalidAfterQuarantine)
        XCTAssertFalse(CodeSignatureInspector.inspect(appURL: app).valid)
    }

    func testT33ClaudeSignatureIsValid() {
        let inspection = CodeSignatureInspector.inspect(appURL: URL(fileURLWithPath: "/Applications/Claude.app"))
        XCTAssertTrue(inspection.valid)
        XCTAssertEqual(inspection.status, "valid")
        XCTAssertTrue((inspection.signer ?? "").localizedCaseInsensitiveContains("Anthropic"))
    }

    func testT34UnsignedFixture() throws {
        let root = try FixtureFactory.makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let app = try FixtureFactory.makeApp(
            in: root,
            name: "Unsigned",
            bundleIdentifier: "com.example.unsigned",
            version: "1.0.0"
        )
        let inspection = CodeSignatureInspector.inspect(appURL: app)
        XCTAssertFalse(inspection.valid)
        XCTAssertEqual(inspection.status, "unsigned")
    }

    func testT35UnreadableContentsDoNotCrash() throws {
        let root = try FixtureFactory.makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let app = try FixtureFactory.makeApp(
            in: root,
            name: "Claude",
            bundleIdentifier: "com.anthropic.claudefordesktop",
            version: "20.3155.2",
            asarFiles: ["index.js": Data("device_check_token".utf8)]
        )
        let resources = app.appendingPathComponent("Contents/Resources")
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: resources.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: resources.path) }
        let identity = AppInventory(directories: [root]).identity(for: app)
        let result = BundleScanner(packs: [FixtureFactory.claudePack()]).scan(appURL: app, identity: identity)
        XCTAssertNotNil(result.scanError ?? result.evidence.first { $0.kind == "permission" }?.detail)
        let finding = Scorer.score(result)
        XCTAssertNotNil(finding)
    }

    func testT36CurrentClaudeIsNotCritical() throws {
        let coordinator = try ScanCoordinator(
            inventory: AppInventory(directories: [URL(fileURLWithPath: "/Applications")]),
            store: ResultStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("aiprintguard-live-\(UUID().uuidString)"))
        )
        let report = coordinator.scan()
        let claude = try XCTUnwrap(report.findings.first { $0.identity.bundleIdentifier == "com.anthropic.claudefordesktop" })
        XCTAssertNotEqual(claude.severity, .critical)
        XCTAssertEqual(claude.identity.version, "20.3155.2")
    }

    func testT37CurrentClaudeLeftoversAreInfoAtMost() throws {
        let coordinator = try ScanCoordinator(
            inventory: AppInventory(directories: [URL(fileURLWithPath: "/Applications")]),
            store: ResultStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("aiprintguard-live-\(UUID().uuidString)"))
        )
        let report = coordinator.scan()
        let claude = try XCTUnwrap(report.findings.first { $0.identity.bundleIdentifier == "com.anthropic.claudefordesktop" })
        XCTAssertTrue(claude.severity == .info || claude.severity == .clean)
    }

    func testT38FullScanWritesResultFile() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("aiprintguard-full-\(UUID().uuidString)")
        let store = ResultStore(directory: directory)
        let coordinator = try ScanCoordinator(store: store)
        let report = coordinator.scan()
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.lastScanURL.path))
        XCTAssertFalse(report.findings.isEmpty)
        let loaded = try XCTUnwrap(try store.load())
        XCTAssertEqual(loaded.findings.count, report.findings.count)
    }

    func testReportCriticalitySummary() throws {
        let identity = AppIdentity(path: "/a", bundleIdentifier: "a", name: "A", version: "1", signer: nil, signatureValid: true, signatureStatus: "valid")
        let report = ScanReport(
            status: .idle,
            findings: [
                Finding(identity: identity, severity: .info, summary: "", evidence: []),
                Finding(identity: identity, severity: .clean, summary: "", evidence: [])
            ]
        )
        XCTAssertEqual(report.highestSeverity, .info)
        XCTAssertEqual(report.count(of: .info), 1)
        XCTAssertEqual(report.menuBarLabel, "INFO 1")
        XCTAssertTrue(report.criticalityLine.contains("Highest criticality: INFO"))
        XCTAssertEqual(Severity.critical.meaning.contains("payload"), true)
    }

    func testT39MenuBarStatesFollowRealResults() throws {
        let root = try FixtureFactory.makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try FixtureFactory.makeApp(
            in: root,
            name: "Claude",
            bundleIdentifier: "com.anthropic.claudefordesktop",
            version: "20.3155.1"
        )
        let coordinator = try ScanCoordinator(
            inventory: AppInventory(directories: [root]),
            packs: [FixtureFactory.claudePack()],
            store: ResultStore(directory: root.appendingPathComponent("support"))
        )
        let session = ScanSession(coordinator: coordinator)
        XCTAssertEqual(session.menuBarState, .idle)
        session.beginScanning()
        XCTAssertEqual(session.menuBarState, .scanning)
        let report = session.scanSynchronously()
        XCTAssertEqual(report.status, .finding)
        XCTAssertEqual(session.menuBarState, .finding)
    }

    func testT40FindingsComeFromRealScan() throws {
        let root = try FixtureFactory.makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try FixtureFactory.makeApp(
            in: root,
            name: "Claude",
            bundleIdentifier: "com.anthropic.claudefordesktop",
            version: "20.3155.2",
            extraFiles: ["Contents/Resources/umber-finch.bin": Data("payload".utf8)]
        )
        let coordinator = try ScanCoordinator(
            inventory: AppInventory(directories: [root]),
            packs: [FixtureFactory.claudePack()],
            store: ResultStore(directory: root.appendingPathComponent("support"))
        )
        let session = ScanSession(coordinator: coordinator)
        let report = session.scanSynchronously()
        XCTAssertEqual(session.visibleFindings, report.findings)
        XCTAssertEqual(session.visibleFindings.first?.severity, .critical)
        XCTAssertTrue(session.visibleFindings.first?.evidence.contains { $0.kind == "payload" } ?? false)
    }

    func testT41UpdateURLComesFromRulePack() throws {
        let finding = try scoreFixture(version: "20.3155.1")
        XCTAssertEqual(VendorLink.downloadURL(for: finding)?.absoluteString, "https://claude.ai/download")
    }

    func testT42StoredScanHasNoSensitiveMaterial() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("aiprintguard-privacy-\(UUID().uuidString)")
        let store = ResultStore(directory: directory)
        let coordinator = try ScanCoordinator(
            inventory: AppInventory(directories: [URL(fileURLWithPath: "/Applications")]),
            store: store
        )
        _ = coordinator.scan()
        let data = try Data(contentsOf: store.lastScanURL)
        XCTAssertFalse(ResultStore.containsSensitiveMaterial(data))
        let text = String(decoding: data, as: UTF8.self).lowercased()
        XCTAssertFalse(text.contains("sessionkey"))
        XCTAssertFalse(text.contains("authorization"))
    }

    func testQuarantineRejectsSymlinkTarget() throws {
        let root = try FixtureFactory.makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let real = root.appendingPathComponent("umber-finch.bin")
        try Data("payload".utf8).write(to: real)
        let link = root.appendingPathComponent("link.bin")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        let vault = QuarantineVault(root: root.appendingPathComponent("vault"))
        XCTAssertThrowsError(
            try vault.quarantine(file: link, confirmed: true, owningApp: nil)
        )
        XCTAssertTrue(FileManager.default.fileExists(atPath: real.path))
        XCTAssertEqual(try vault.records().count, 0)
    }

    func testQuarantineRejectsUnexpectedScanHash() throws {
        let root = try FixtureFactory.makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("umber-finch.bin")
        try Data("payload".utf8).write(to: file)
        let vault = QuarantineVault(root: root.appendingPathComponent("vault"))
        XCTAssertThrowsError(
            try vault.quarantine(
                file: file,
                confirmed: true,
                owningApp: nil,
                expectedSHA256: String(repeating: "a", count: 64)
            )
        ) { error in
            XCTAssertEqual(error as? AIPrintGuardError, .hashMismatch)
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
    }

    func testMachOFatMalformedDoesNotCrash() throws {
        let root = try FixtureFactory.makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let binary = root.appendingPathComponent("evil-fat")
        var data = Data()
        data.appendTestUInt32BE(0xcafebabe)
        data.appendTestUInt32BE(1)
        data.appendTestUInt32BE(0)
        data.appendTestUInt32BE(0)
        data.appendTestUInt32BE(0)
        data.appendTestUInt64BE(UInt64.max)
        data.appendTestUInt64BE(1024)
        try data.write(to: binary)
        _ = try MachOInspector.inspect(binary)
    }

    func testPatchedLoaderStringsAreNotClean() throws {
        let finding = try scoreFixture(version: "20.3155.2", asar: "sendUmberFinch umber-finch")
        XCTAssertEqual(finding.severity, .info)
        XCTAssertTrue(finding.evidence.contains { $0.kind == "loader" })
    }

    func testCorruptASARStillFindsLoaderStrings() throws {
        let root = try FixtureFactory.makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let app = try FixtureFactory.makeApp(
            in: root,
            name: "Claude",
            bundleIdentifier: "com.anthropic.claudefordesktop",
            version: "20.3155.1",
            corruptASAR: true
        )
        let asar = app.appendingPathComponent("Contents/Resources/app.asar")
        try Data("broken-asar sendUmberFinch".utf8).write(to: asar)
        let identity = AppInventory(directories: [root]).identity(for: app)
        let result = BundleScanner(packs: [FixtureFactory.claudePack()]).scan(appURL: app, identity: identity)
        let finding = try XCTUnwrap(Scorer.score(result))
        XCTAssertEqual(finding.severity, .critical)
        XCTAssertNotNil(result.scanError)
    }

    private func scoreFixture(
        version: String,
        asar: String? = nil,
        extra: [String: Data] = [:]
    ) throws -> Finding {
        let root = try FixtureFactory.makeRoot()
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        var asarFiles: [String: Data] = [:]
        if let asar {
            asarFiles["index.js"] = Data(asar.utf8)
        }
        let app = try FixtureFactory.makeApp(
            in: root,
            name: "Claude",
            bundleIdentifier: "com.anthropic.claudefordesktop",
            version: version,
            asarFiles: asarFiles,
            extraFiles: extra
        )
        let identity = AppInventory(directories: [root]).identity(for: app)
        let result = BundleScanner(packs: [FixtureFactory.claudePack()]).scan(appURL: app, identity: identity)
        return try XCTUnwrap(Scorer.score(result))
    }
}

private extension Data {
    mutating func appendTestUInt32BE(_ value: UInt32) {
        var big = value.bigEndian
        Swift.withUnsafeBytes(of: &big) { append(contentsOf: $0) }
    }

    mutating func appendTestUInt64BE(_ value: UInt64) {
        var big = value.bigEndian
        Swift.withUnsafeBytes(of: &big) { append(contentsOf: $0) }
    }
}
