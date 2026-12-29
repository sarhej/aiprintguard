import AIPrintGuardEngine
import SwiftUI

enum SeverityStyle {
    static func color(for severity: Severity) -> Color {
        switch severity {
        case .critical: return Color(red: 0.75, green: 0.12, blue: 0.16)
        case .warning: return Color(red: 0.82, green: 0.45, blue: 0.05)
        case .info: return Color(red: 0.12, green: 0.42, blue: 0.72)
        case .clean: return Color(red: 0.12, green: 0.52, blue: 0.32)
        }
    }
}

struct SeverityBadge: View {
    let severity: Severity

    var body: some View {
        Text(severity.label)
            .font(.caption.weight(.bold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .foregroundStyle(.white)
            .background(SeverityStyle.color(for: severity), in: Capsule())
            .accessibilityLabel("Criticality \(severity.label)")
    }
}
