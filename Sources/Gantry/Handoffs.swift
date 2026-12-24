import AppKit
import GantryCore
import SwiftUI

enum HandoffLauncher {
    /// The first installed app that can take the handoff.
    private static func appURL(for handoff: Handoff) -> URL? {
        handoff.bundleIDs.lazy.compactMap(BrowserCatalog.appURL(bundleID:)).first
    }

    static func isInstalled(_ handoff: Handoff) -> Bool { appURL(for: handoff) != nil }

    static func isInstalled(_ app: HandoffApp) -> Bool {
        app.bundleIDs.contains { BrowserCatalog.appURL(bundleID: $0) != nil }
    }

    /// Returns false if none of the handoff's apps is installed, in which case nothing was
    /// started and `completion` is never called (the caller routes the link as usual).
    ///
    /// As with `Launcher.open`, an installed app can still fail to launch. `completion` runs on
    /// the main thread once the system reports the outcome, with the error if there was one.
    static func open(_ handoff: Handoff, completion: @escaping (Error?) -> Void) -> Bool {
        guard let appURL = appURL(for: handoff) else { return false }
        NSWorkspace.shared.open([handoff.url], withApplicationAt: appURL, configuration: .init()) { _, error in
            DispatchQueue.main.async { completion(error) }
        }
        return true
    }
}

/// The Apps tab: one switch per desktop app that can take over its own links.
struct HandoffSettings: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        Form {
            switches
        }
        .formStyle(.grouped)
    }

    private var switches: some View {
        Section {
            ForEach(HandoffApp.allCases, id: \.self) { app in
                let installed = HandoffLauncher.isInstalled(app)
                Toggle(
                    isOn: Binding(
                        get: { state.config.isHandoffEnabled(app) },
                        set: { state.config.setHandoff(app, enabled: $0) })
                ) {
                    Text(app.title)
                    Text(installed ? app.summary : "Not installed, so these links are routed as usual.")
                }
            }
        } header: {
            Text("Open in the desktop app")
        } footer: {
            Text("Applies to links that no rule matches. A matching rule wins, and so does the “always ask” key.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
