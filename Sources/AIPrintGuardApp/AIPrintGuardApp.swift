import AIPrintGuardEngine
import AppKit
import SwiftUI
import UserNotifications

@main
enum AIPrintGuardMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow?
    private var statusItem: NSStatusItem?
    private let model = AppModel()

    func applicationDidFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        setupStatusItem()
        showFindingsWindow()
        NSApp.activate()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showFindingsWindow()
        return true
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName: "checkmark.shield", accessibilityDescription: "AIPrintGuard")
        item.button?.imagePosition = .imageLeading
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Scan now", action: #selector(scanNow), keyEquivalent: "r"))
        menu.addItem(NSMenuItem(title: "Open findings", action: #selector(openFindings), keyEquivalent: "o"))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit AIPrintGuard", action: #selector(quit), keyEquivalent: "q"))
        menu.items.forEach { $0.target = self }
        item.menu = menu
        statusItem = item
        model.onStatusChange = { [weak self] in
            self?.refreshStatusItem()
        }
        refreshStatusItem()
    }

    private func refreshStatusItem() {
        let symbol: String
        if model.status == .scanning {
            symbol = "arrow.triangle.2.circlepath"
        } else if let highest = model.session.report?.highestSeverity {
            symbol = highest.menuSymbol
        } else {
            symbol = "checkmark.shield"
        }
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: model.statusLine)
        image?.isTemplate = model.status == .scanning || model.session.report?.highestSeverity == nil
        statusItem?.button?.image = image
        statusItem?.button?.title = " \(model.session.report?.menuBarLabel ?? (model.status == .scanning ? "SCAN" : "OK"))"
        statusItem?.button?.toolTip = model.statusLine
        NSApp.dockTile.badgeLabel = model.dockBadge
    }

    @objc private func scanNow() {
        model.scan()
    }

    @objc private func openFindings() {
        showFindingsWindow()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    private func showFindingsWindow() {
        if window == nil {
            let hosting = NSHostingView(rootView: FindingsView(model: model))
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 980, height: 640),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered,
                defer: false
            )
            window.title = "AIPrintGuard findings"
            window.contentView = hosting
            window.minSize = NSSize(width: 860, height: 560)
            window.center()
            window.isReleasedWhenClosed = false
            self.window = window
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }
}

@MainActor
final class AppModel: ObservableObject {
    let session: ScanSession
    private let watcher: BundleWatcher
    @Published var status: ScanStatus = .idle
    @Published var findings: [Finding] = []
    @Published var selectedFindingID: String?
    @Published var lastError: String?
    @Published var quarantineRecords: [QuarantineRecord] = []
    var onStatusChange: (() -> Void)?

    private let vault = QuarantineVault()
    private var lastNotificationKey: String?

    init() {
        let coordinator = try! ScanCoordinator()
        self.session = ScanSession(coordinator: coordinator)
        let paths = [
            "/Applications",
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path
        ]
        self.watcher = BundleWatcher(paths: paths)
        self.session.onChange = { [weak self] in
            if Thread.isMainThread {
                self?.refreshFromSession()
            } else {
                DispatchQueue.main.async {
                    self?.refreshFromSession()
                }
            }
        }
        self.watcher.onChange = { [weak self] in
            Task { @MainActor in
                guard let self, self.status != .scanning else { return }
                self.scan()
            }
        }
        refreshFromSession()
        reloadVault()
        watcher.start()
        scan()
        Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshFromSession()
            }
        }
    }

    var statusLine: String {
        if status == .scanning {
            return "Scanning installed apps"
        }
        if let report = session.report {
            return report.criticalityLine
        }
        return "No scan yet"
    }

    var dockBadge: String? {
        guard status != .scanning, let highest = session.report?.highestSeverity, highest != .clean else {
            return nil
        }
        return highest.label
    }

    func scan() {
        session.scan()
        refreshFromSession()
    }

    func refreshFromSession() {
        status = session.status
        findings = session.visibleFindings
        if selectedFindingID == nil {
            selectedFindingID = findings.first?.id
        }
        if session.menuBarState == .finding, let report = session.report {
            let key = "\(report.scannedAt.timeIntervalSince1970)-\(report.highestSeverity?.rawValue ?? "none")"
            if key != lastNotificationKey {
                lastNotificationKey = key
                notifyFindings()
            }
        }
        onStatusChange?()
    }

    func selectedFinding() -> Finding? {
        findings.first { $0.id == selectedFindingID }
    }

    func openDownload(for finding: Finding) {
        guard let url = VendorLink.downloadURL(for: finding) else { return }
        NSWorkspace.shared.open(url)
    }

    func quarantinePayload(for finding: Finding) {
        guard let evidence = finding.evidence.first(where: { $0.kind == "payload" }),
              let path = evidence.path else {
            lastError = "No scanner payload is available to quarantine."
            return
        }
        let alert = NSAlert()
        alert.messageText = "Quarantine scanner payload?"
        alert.informativeText = "This moves \(URL(fileURLWithPath: path).lastPathComponent) out of \(finding.identity.name). The app signature will break and the vendor app may refuse to launch until the official updater restores a clean build."
        alert.addButton(withTitle: "Quarantine")
        alert.addButton(withTitle: "Cancel")
        alert.alertStyle = .warning
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do {
            _ = try vault.quarantine(
                file: URL(fileURLWithPath: path),
                confirmed: true,
                owningApp: URL(fileURLWithPath: finding.identity.path),
                expectedSHA256: evidence.sha256
            )
            reloadVault()
            scan()
        } catch {
            lastError = error.localizedDescription
        }
    }

    func restore(_ record: QuarantineRecord) {
        do {
            try vault.restore(id: record.id)
            reloadVault()
            scan()
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func reloadVault() {
        quarantineRecords = (try? vault.records()) ?? []
    }

    private func notifyFindings() {
        guard let highest = findings.map(\.severity).min(), highest == .critical || highest == .warning else {
            return
        }
        let content = UNMutableNotificationContent()
        content.title = "AIPrintGuard"
        content.body = highest == .critical
            ? "A device-scan payload or loader was found."
            : "An affected app version is installed."
        let request = UNNotificationRequest(identifier: "aiprintguard-finding", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}

struct FindingsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            CriticalityHeader(model: model)
            Divider()
            NavigationSplitView {
                List(model.findings, selection: $model.selectedFindingID) { finding in
                    HStack(alignment: .center, spacing: 10) {
                        SeverityBadge(severity: finding.severity)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(finding.identity.name)
                                .font(.headline)
                            Text(finding.identity.version)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 4)
                    .tag(finding.id)
                }
                .navigationSplitViewColumnWidth(min: 240, ideal: 280, max: 340)
                .navigationTitle("Findings")
            } detail: {
                if let finding = model.selectedFinding() {
                    FindingDetailView(model: model, finding: finding)
                } else if model.status == .scanning {
                    Text("Scanning installed apps…")
                        .foregroundStyle(.secondary)
                } else {
                    Text("No scan findings yet.")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if !model.quarantineRecords.isEmpty {
                QuarantineListView(model: model)
            }
        }
        .alert("AIPrintGuard", isPresented: Binding(
            get: { model.lastError != nil },
            set: { if !$0 { model.lastError = nil } }
        )) {
            Button("OK", role: .cancel) { model.lastError = nil }
        } message: {
            Text(model.lastError ?? "")
        }
        .toolbar {
            Button(model.status == .scanning ? "Scanning…" : "Scan now") {
                model.scan()
            }
        }
    }
}

struct CriticalityHeader: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Scan criticality")
                        .font(.headline)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                if model.status == .scanning {
                    ProgressView()
                        .controlSize(.small)
                    Text("Scanning")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                } else if let highest = model.session.report?.highestSeverity {
                    SeverityBadge(severity: highest)
                }
            }
            if let report = model.session.report {
                HStack(spacing: 10) {
                    ForEach(Severity.allCases, id: \.self) { severity in
                        SeverityCountTile(
                            severity: severity,
                            count: report.count(of: severity)
                        )
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
    }

    private var subtitle: String {
        if model.status == .scanning, model.session.report == nil {
            return "Reading installed apps"
        }
        if let report = model.session.report {
            return report.criticalityLine
        }
        return "No scan report yet"
    }
}

struct SeverityCountTile: View {
    let severity: Severity
    let count: Int

    var body: some View {
        VStack(spacing: 4) {
            Text("\(count)")
                .font(.title2.monospacedDigit().weight(.semibold))
                .foregroundStyle(SeverityStyle.color(for: severity))
            Text(severity.label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(SeverityStyle.color(for: severity).opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(severity.label) \(count)")
    }
}

struct FindingDetailView: View {
    @ObservedObject var model: AppModel
    let finding: Finding

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .center, spacing: 12) {
                    Text(finding.identity.name)
                        .font(.largeTitle)
                    SeverityBadge(severity: finding.severity)
                }
                Text(finding.severity.meaning)
                    .foregroundStyle(SeverityStyle.color(for: finding.severity))
                Text(finding.summary)
                LabeledContent("Version", value: finding.identity.version)
                LabeledContent("Bundle ID", value: finding.identity.bundleIdentifier)
                LabeledContent("Signer", value: finding.identity.signer ?? "None")
                LabeledContent("Signature", value: finding.identity.signatureStatus)
                LabeledContent("Path", value: finding.identity.path)
                if let scanError = finding.scanError {
                    Text(scanError)
                        .foregroundStyle(.red)
                }
                Divider()
                Text("Evidence")
                    .font(.headline)
                ForEach(finding.evidence) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.title)
                            .font(.subheadline.weight(.semibold))
                        Text(item.detail)
                            .foregroundStyle(.secondary)
                        if let path = item.path {
                            Text(path)
                                .font(.caption)
                                .textSelection(.enabled)
                        }
                        if let hash = item.sha256 {
                            Text(hash)
                                .font(.caption.monospaced())
                                .textSelection(.enabled)
                        }
                    }
                    .padding(.bottom, 8)
                }
                HStack {
                    if finding.evidence.contains(where: { $0.kind == "payload" }) {
                        Button("Quarantine payload") {
                            model.quarantinePayload(for: finding)
                        }
                    }
                    if finding.downloadURL != nil {
                        Button("Open vendor download") {
                            model.openDownload(for: finding)
                        }
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct QuarantineListView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Quarantine vault")
                .font(.headline)
            ForEach(model.quarantineRecords) { record in
                HStack {
                    VStack(alignment: .leading) {
                        Text(URL(fileURLWithPath: record.originalPath).lastPathComponent)
                        Text(record.sha256)
                            .font(.caption.monospaced())
                    }
                    Spacer()
                    Button("Restore") {
                        model.restore(record)
                    }
                }
            }
        }
        .padding()
        .background(.bar)
    }
}
