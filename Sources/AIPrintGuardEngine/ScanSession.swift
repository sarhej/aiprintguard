import Foundation

public final class ScanSession: @unchecked Sendable {
    public private(set) var status: ScanStatus = .idle
    public private(set) var report: ScanReport?
    public var onChange: (() -> Void)?

    private let coordinator: ScanCoordinator
    private let queue = DispatchQueue(label: "app.aiprintguard.session")

    public init(coordinator: ScanCoordinator) {
        self.coordinator = coordinator
        self.report = try? coordinator.store.load()
        if let report {
            status = report.status == .finding ? .finding : .idle
        }
    }

    public var menuBarState: ScanStatus {
        if status == .scanning {
            return .scanning
        }
        if let highest = report?.highestSeverity, highest != .clean {
            return .finding
        }
        return .idle
    }

    public var visibleFindings: [Finding] {
        report?.findings ?? []
    }

    public func beginScanning() {
        status = .scanning
        onChange?()
    }

    public func scan() {
        guard status != .scanning else { return }
        beginScanning()
        queue.async { [weak self] in
            guard let self else { return }
            let report = self.coordinator.scan()
            DispatchQueue.main.async {
                self.report = report
                self.status = report.status == .finding ? .finding : .idle
                self.onChange?()
            }
        }
    }

    public func scanSynchronously() -> ScanReport {
        status = .scanning
        let report = coordinator.scan()
        self.report = report
        status = report.status == .finding ? .finding : .idle
        return report
    }
}

public enum VendorLink {
    public static func downloadURL(for finding: Finding) -> URL? {
        guard let raw = finding.downloadURL else { return nil }
        return URL(string: raw)
    }
}
