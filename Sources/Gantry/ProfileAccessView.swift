import AppKit
import GantryCore
import SwiftUI

/// Only presented for a denied read. Ordinary scans never change permissions.
struct ProfileAccessView: View {
    let browser: BrowserOption
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var confirmingReset = false
    @State private var resetting = false
    @State private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Show \(browser.name) profiles").font(.title2.bold())
            Text(
                "Gantry needs permission to read the profile list. If it finds more than one profile, you can choose them individually."
            )
            Text(
                "1. Open System Settings → Privacy & Security → Files & Folders.\n2. Expand Gantry and allow access to \(browser.name) data.\n3. Return here. Gantry will rescan automatically."
            )
            .lineSpacing(4)
            Button("Open Files & Folders") {
                let url = URL(
                    string: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders")!
                if !NSWorkspace.shared.open(url) {
                    message = "Couldn’t open System Settings. Follow the steps above to open it manually."
                }
            }

            if #available(macOS 27, *), ProfileAccessReset.available {
                Divider()
                Text("Already allowed?").font(.headline)
                Text(
                    "After an update, macOS may still remember an older copy of Gantry. If access is on and Rescan still fails, you can reset Gantry’s app data permissions and allow access again."
                )
                Button("Reset App Data Permissions…") { confirmingReset = true }
                    .alert("Reset Gantry’s access to other apps’ data?", isPresented: $confirmingReset) {
                        Button("Cancel", role: .cancel) {}
                        Button("Reset Permissions", role: .destructive) { reset() }
                    } message: {
                        Text(
                            "macOS will forget every allow and deny decision for Gantry’s access to other apps’ data. You’ll need to allow each browser again. This grants no access and leaves your rules and browser data intact."
                        )
                    }
            }

            if let message {
                Text(message).font(.callout).textSelection(.enabled)
            }
            HStack {
                if resetting { ProgressView().controlSize(.small) }
                Spacer()
                Button("Rescan") { retry() }
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(24)
        .frame(width: 460)
        .disabled(resetting)
        .interactiveDismissDisabled(resetting)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            if !resetting && !confirmingReset { retry() }
        }
        .onReceive(state.$catalog) { catalog in
            if !isBlocked(in: catalog) { dismiss() }
        }
    }

    private func isBlocked(in catalog: [BrowserOption]) -> Bool {
        catalog.contains { $0.target.isSame(as: browser.target) && $0.profileIssue == .accessDenied }
    }

    private func retry() {
        state.refresh()
        if isBlocked(in: state.catalog) {
            message = "Access is still blocked. Check that \(browser.name) is enabled under Gantry."
        }
    }

    private func reset() {
        // Access might have changed while the confirmation was open.
        state.refresh()
        guard !resetting, isBlocked(in: state.catalog) else { return }
        resetting = true
        Task { @MainActor in
            let succeeded = await Task.detached { ProfileAccessReset.run() }.value
            resetting = false
            if succeeded {
                // Register the current build's request before sending the user back to Settings.
                state.refresh()
                message =
                    "Permissions reset. Open Files & Folders and allow each browser you want to use with profiles."
            } else {
                message =
                    "macOS couldn’t reset access. You can try this command in Terminal, then click Rescan and repeat the steps above.\n\(ProfileAccessReset.command)"
            }
        }
    }
}

private enum ProfileAccessReset {
    private static let bundleID = "net.vhata.gantry"
    private static let arguments = ["reset", "SystemPolicyAppDataDetailed", bundleID]
    static let command = (["tccutil"] + arguments).joined(separator: " ")

    // A scratch run must never reset the installed app's permissions.
    static var available: Bool {
        guard let id = Bundle.main.bundleIdentifier else { return false }
        return ProcessInfo.processInfo.environment["GANTRY_CONFIG_DIR"] == nil && BundleID.same(id, bundleID)
    }

    static func run() -> Bool {
        guard available else { return false }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationReason == .exit && process.terminationStatus == 0
        } catch {
            return false
        }
    }
}
