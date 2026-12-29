import AIPrintGuardEngine
import Foundation

@main
struct AIPrintGuardCLI {
    static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        let command = args.first ?? "scan"
        do {
            switch command {
            case "scan":
                let coordinator = try ScanCoordinator()
                let report = coordinator.scan()
                if args.contains("--json") {
                    let encoder = JSONEncoder()
                    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                    encoder.dateEncodingStrategy = .iso8601
                    let data = try encoder.encode(report)
                    FileHandle.standardOutput.write(data)
                    FileHandle.standardOutput.write(Data("\n".utf8))
                } else {
                    print("AIPrintGuard scan \(ISO8601DateFormatter().string(from: report.scannedAt))")
                    print(report.criticalityLine)
                    print("Findings: \(report.findings.count)")
                    for finding in report.findings {
                        print("[\(finding.severity.label)] \(finding.identity.name) \(finding.identity.version) — \(finding.summary)")
                        print("  \(finding.severity.meaning)")
                    }
                    if !report.errors.isEmpty {
                        print("Errors:")
                        for error in report.errors {
                            print("- \(error)")
                        }
                    }
                    print("Wrote \(coordinator.store.lastScanURL.path)")
                }
                if report.findings.contains(where: { $0.severity == .critical }) {
                    exit(2)
                }
            default:
                FileHandle.standardError.write(Data("Usage: aiprintguard-cli scan [--json]\n".utf8))
                exit(1)
            }
        } catch {
            FileHandle.standardError.write(Data("\(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }
}
