import Foundation

public enum Scorer {
    public static func score(_ result: BundleScanResult) -> Finding? {
        let identity = result.identity
        let pack = result.pack
        let evidence = result.evidence
        let hasPayload = evidence.contains { $0.kind == "payload" }
        let hasLoader = evidence.contains { $0.kind == "loader" }
        let hasLeftover = evidence.contains { $0.kind == "leftover" }
        let hasCapability = evidence.contains { $0.kind == "capability" }
        let hasPermission = evidence.contains { $0.kind == "permission" }
        let affected = pack?.isAffected(version: identity.version) ?? false
        let patched = pack?.isPatched(version: identity.version) ?? false

        if result.scanError != nil && pack != nil && !hasPayload && !hasLoader && !hasPermission {
            return Finding(
                identity: identity,
                severity: .warning,
                summary: "Scan error while inspecting \(identity.name).",
                evidence: evidence,
                downloadURL: pack?.downloadURL,
                scanError: result.scanError
            )
        }

        if hasPayload || (affected && hasLoader) {
            return Finding(
                identity: identity,
                severity: .critical,
                summary: "\(identity.name) contains an active device-scan payload or loader.",
                evidence: evidence,
                downloadURL: pack?.downloadURL,
                scanError: result.scanError
            )
        }

        if affected && !hasPayload {
            return Finding(
                identity: identity,
                severity: .warning,
                summary: "\(identity.name) \(identity.version) is below the patched release.",
                evidence: evidence,
                downloadURL: pack?.downloadURL,
                scanError: result.scanError
            )
        }

        if hasPermission {
            return Finding(
                identity: identity,
                severity: .warning,
                summary: "\(identity.name) contents could not be fully read.",
                evidence: evidence,
                downloadURL: pack?.downloadURL,
                scanError: result.scanError
            )
        }

        if hasLoader {
            return Finding(
                identity: identity,
                severity: .info,
                summary: "\(identity.name) still contains active loader strings.",
                evidence: evidence,
                downloadURL: pack?.downloadURL,
                scanError: result.scanError
            )
        }

        if hasLeftover || hasCapability {
            return Finding(
                identity: identity,
                severity: .info,
                summary: "\(identity.name) has leftover fingerprinting strings or native scan capability.",
                evidence: evidence,
                downloadURL: pack?.downloadURL,
                scanError: result.scanError
            )
        }

        if pack != nil && patched {
            return Finding(
                identity: identity,
                severity: .clean,
                summary: "\(identity.name) \(identity.version) is patched and has no scanner payload.",
                evidence: evidence,
                downloadURL: pack?.downloadURL,
                scanError: result.scanError
            )
        }

        return nil
    }

    public static func sorted(_ findings: [Finding]) -> [Finding] {
        findings.sorted { lhs, rhs in
            if lhs.severity != rhs.severity {
                return lhs.severity < rhs.severity
            }
            return lhs.identity.name.localizedCaseInsensitiveCompare(rhs.identity.name) == .orderedAscending
        }
    }
}
