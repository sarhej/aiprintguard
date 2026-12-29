import Foundation

public enum Severity: String, Codable, Sendable, Comparable, CaseIterable, Hashable {
    case critical
    case warning
    case info
    case clean

    public static func < (lhs: Severity, rhs: Severity) -> Bool {
        lhs.rank < rhs.rank
    }

    public var rank: Int {
        switch self {
        case .critical: return 0
        case .warning: return 1
        case .info: return 2
        case .clean: return 3
        }
    }

    public var label: String {
        rawValue.uppercased()
    }

    public var meaning: String {
        switch self {
        case .critical:
            return "Active scanner payload or loader found. Review and quarantine if confirmed."
        case .warning:
            return "Affected app version or unreadable contents. Update or inspect the app."
        case .info:
            return "Leftover fingerprinting strings or native scan capability. Not an active scanner by itself."
        case .clean:
            return "Patched app with no scanner payload and no active loader."
        }
    }

    public var menuSymbol: String {
        switch self {
        case .critical: return "xmark.shield.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .info: return "info.circle.fill"
        case .clean: return "checkmark.shield.fill"
        }
    }
}

public enum ScanStatus: String, Codable, Sendable {
    case idle
    case scanning
    case finding
}

public struct AppIdentity: Codable, Sendable, Equatable {
    public var path: String
    public var bundleIdentifier: String
    public var name: String
    public var version: String
    public var signer: String?
    public var signatureValid: Bool
    public var signatureStatus: String

    public init(
        path: String,
        bundleIdentifier: String,
        name: String,
        version: String,
        signer: String?,
        signatureValid: Bool,
        signatureStatus: String
    ) {
        self.path = path
        self.bundleIdentifier = bundleIdentifier
        self.name = name
        self.version = version
        self.signer = signer
        self.signatureValid = signatureValid
        self.signatureStatus = signatureStatus
    }
}

public struct Evidence: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var kind: String
    public var title: String
    public var detail: String
    public var path: String?
    public var sha256: String?

    public init(
        id: String = UUID().uuidString,
        kind: String,
        title: String,
        detail: String,
        path: String? = nil,
        sha256: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.detail = detail
        self.path = path
        self.sha256 = sha256
    }
}

public struct Finding: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var identity: AppIdentity
    public var severity: Severity
    public var summary: String
    public var evidence: [Evidence]
    public var downloadURL: String?
    public var scanError: String?

    public init(
        identity: AppIdentity,
        severity: Severity,
        summary: String,
        evidence: [Evidence],
        downloadURL: String? = nil,
        scanError: String? = nil
    ) {
        self.id = identity.path
        self.identity = identity
        self.severity = severity
        self.summary = summary
        self.evidence = evidence
        self.downloadURL = downloadURL
        self.scanError = scanError
    }
}

public struct ScanReport: Codable, Sendable, Equatable {
    public var scannedAt: Date
    public var status: ScanStatus
    public var findings: [Finding]
    public var errors: [String]

    public init(scannedAt: Date = Date(), status: ScanStatus, findings: [Finding], errors: [String] = []) {
        self.scannedAt = scannedAt
        self.status = status
        self.findings = findings
        self.errors = errors
    }

    public var highestSeverity: Severity? {
        findings.map(\.severity).min()
    }

    public func count(of severity: Severity) -> Int {
        findings.filter { $0.severity == severity }.count
    }

    public var criticalityLine: String {
        let highest = highestSeverity?.label ?? "NONE"
        return "Highest criticality: \(highest) · Critical \(count(of: .critical)) · Warning \(count(of: .warning)) · Info \(count(of: .info)) · Clean \(count(of: .clean))"
    }

    public var menuBarLabel: String {
        if status == .scanning {
            return "SCAN"
        }
        guard let highest = highestSeverity else {
            return "OK"
        }
        let count = count(of: highest)
        switch highest {
        case .critical: return "CRIT \(count)"
        case .warning: return "WARN \(count)"
        case .info: return "INFO \(count)"
        case .clean: return "OK"
        }
    }
}

public struct QuarantineRecord: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var originalPath: String
    public var vaultPath: String
    public var sha256: String
    public var quarantinedAt: Date
    public var signatureInvalidAfterQuarantine: Bool

    public init(
        id: String = UUID().uuidString,
        originalPath: String,
        vaultPath: String,
        sha256: String,
        quarantinedAt: Date = Date(),
        signatureInvalidAfterQuarantine: Bool
    ) {
        self.id = id
        self.originalPath = originalPath
        self.vaultPath = vaultPath
        self.sha256 = sha256
        self.quarantinedAt = quarantinedAt
        self.signatureInvalidAfterQuarantine = signatureInvalidAfterQuarantine
    }
}

public enum AIPrintGuardError: Error, Equatable, LocalizedError {
    case confirmationRequired
    case fileMissing(String)
    case hashMismatch
    case vaultRecordMissing(String)
    case io(String)

    public var errorDescription: String? {
        switch self {
        case .confirmationRequired:
            return "Quarantine requires explicit confirmation."
        case .fileMissing(let path):
            return "File missing: \(path)"
        case .hashMismatch:
            return "Vault copy hash does not match the recorded hash."
        case .vaultRecordMissing(let id):
            return "Quarantine record missing: \(id)"
        case .io(let message):
            return message
        }
    }
}
