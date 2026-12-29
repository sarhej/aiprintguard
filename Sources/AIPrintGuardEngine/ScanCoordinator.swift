import Foundation

public struct ScanCoordinator: Sendable {
    public var inventory: AppInventory
    public var packs: [RulePack]
    public var store: ResultStore

    public init(
        inventory: AppInventory = AppInventory(),
        packs: [RulePack]? = nil,
        store: ResultStore = ResultStore()
    ) throws {
        self.inventory = inventory
        self.packs = try packs ?? RulePackLoader.loadBundled()
        self.store = store
    }

    public func scan(writeResults: Bool = true) -> ScanReport {
        let scanner = BundleScanner(packs: packs)
        var findings: [Finding] = []
        var errors: [String] = []

        for appURL in inventory.discover() {
            let identity = inventory.identity(for: appURL)
            let result = scanner.scan(appURL: appURL, identity: identity)
            if let scanError = result.scanError {
                errors.append("\(identity.name): \(scanError)")
            }
            if let finding = Scorer.score(result) {
                findings.append(finding)
            }
        }

        let sorted = Scorer.sorted(findings)
        let highest = sorted.map(\.severity).min()
        let status: ScanStatus
        if highest == .critical || highest == .warning {
            status = .finding
        } else {
            status = .idle
        }
        let report = ScanReport(status: status, findings: sorted, errors: errors)
        if writeResults {
            do {
                try store.save(report)
            } catch {
                var failed = report
                failed.errors.append(error.localizedDescription)
                return failed
            }
        }
        return report
    }
}
