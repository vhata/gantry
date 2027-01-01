import AppKit
import GantryCore
import SwiftUI

enum PickerOption {
    case browser(BrowserOption)
    case discord(DiscordClient, URL)
    case chooseBrowser

    var name: String {
        switch self {
        case .browser(let option): return option.name
        case .discord(let client, _): return client.title
        case .chooseBrowser: return "Choose Browser…"
        }
    }

    var icon: Image {
        switch self {
        case .browser(let option): return Image(nsImage: option.icon)
        case .discord(_, let app): return Image(nsImage: NSWorkspace.shared.icon(forFile: app.path))
        case .chooseBrowser: return Image(systemName: "globe")
        }
    }
}

final class PickerModel: ObservableObject {
    let url: URL
    /// Why the user is being asked, when it isn't simply that a rule or the default says so.
    let note: String?
    let options: [PickerOption]
    @Published var selected = 0
    let canRemember: Bool
    @Published var remember = false
    var onPick: (PickerOption) -> Void = { _ in }

    init(url: URL, note: String? = nil, options: [PickerOption], canRemember: Bool) {
        self.url = url
        self.note = note
        self.options = options
        self.canRemember = canRemember
    }

    func pick(_ index: Int) {
        guard options.indices.contains(index) else { return }
        onPick(options[index])
    }

    func move(_ delta: Int) {
        guard !options.isEmpty else { return }
        selected = (selected + delta + options.count) % options.count
    }
}

struct PickerView: View {
    @ObservedObject var model: PickerModel

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            VStack(alignment: .leading, spacing: 1) {
                Text(model.url.host ?? model.url.lastPathComponent)
                    .font(.headline).lineLimit(1)
                Text(model.url.absoluteString)
                    .font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
                if let note = model.note {
                    Text(note)
                        .font(.caption).foregroundStyle(.orange)
                        .lineLimit(3).fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 3)
                }
            }
            .padding(.horizontal, 8).padding(.top, 2)

            Divider().padding(.vertical, 4)

            ForEach(Array(model.options.enumerated()), id: \.offset) { index, option in
                let isSelected = index == model.selected
                HStack(spacing: 8) {
                    option.icon.resizable().frame(width: 24, height: 24)
                    Text(option.name).lineLimit(1)
                    Spacer(minLength: 12)
                    if index < 9 {
                        Text("\(index + 1)").font(.caption.monospacedDigit())
                            .foregroundStyle(isSelected ? Color.white.opacity(0.8) : Color.secondary)
                    }
                }
                .padding(.horizontal, 8).padding(.vertical, 5)
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .background(
                    isSelected ? Color.accentColor : Color.clear,
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
                .contentShape(Rectangle())
                .onHover { if $0 { model.selected = index } }
                .onTapGesture { model.pick(index) }
            }

            Divider().padding(.vertical, 4)

            if model.canRemember {
                Toggle("Remember app for this server", isOn: $model.remember)
                    .toggleStyle(.checkbox)
                    .help("Press Space to remember a Discord app. Choosing a browser applies only to this link.")
                    .padding(.horizontal, 8).padding(.bottom, 4)
            }

            Text("↩ open  ·  ⌘C copy link  ·  esc cancel")
                .font(.caption2).foregroundStyle(.secondary)
                .padding(.horizontal, 8).padding(.bottom, 2)
        }
        .padding(8)
        .frame(width: 320)
        .background(VisualEffectBackground())
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .menu
        view.state = .active
        view.blendingMode = .behindWindow
        return view
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

private final class PickerPanel: NSPanel {
    var keyHandler: ((NSEvent) -> Bool)?
    override var canBecomeKey: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, keyHandler?(event) == true { return }
        super.sendEvent(event)
    }
}

/// How a picker ended.
enum PickerOutcome {
    case picked(PickerOption, remember: Bool)
    /// Esc.
    case cancelled
    /// ⌘C: the link is on the clipboard.
    case copied
    /// A click somewhere outside the picker.
    case clickedAway
}

/// Shows a small floating chooser at the mouse pointer.
///
/// The picker stays up until the user answers it: a choice, Esc, ⌘C or a click somewhere else.
/// Losing keyboard focus is not an answer. A browser coming to the front for the previous link
/// takes focus without the user having decided anything about this one, so the panel stays on
/// screen (it floats above other apps) and a click on it gives it the keyboard back.
final class PickerController: NSObject {
    private var panel: PickerPanel?
    private var completion: ((PickerOutcome) -> Void)?
    private var clickMonitors: [Any] = []

    var isShowing: Bool { panel != nil }

    /// The caller must not show a second picker while one is up (`isShowing`); if it does, the
    /// first one ends as `.cancelled` so that its link is still accounted for.
    func show(
        url: URL, note: String? = nil, options: [PickerOption], canRemember: Bool = false,
        completion: @escaping (PickerOutcome) -> Void
    ) {
        finish(.cancelled)
        self.completion = completion

        let model = PickerModel(url: url, note: note, options: options, canRemember: canRemember)
        model.onPick = { [weak self, weak model] option in
            self?.finish(.picked(option, remember: model?.remember == true))
        }

        let host = NSHostingView(rootView: PickerView(model: model))
        let size = host.fittingSize
        let panel = PickerPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = host
        panel.keyHandler = { [weak self, weak model] event in
            guard let self, let model else { return false }
            return self.handleKey(event, model: model)
        }

        // Top-left corner just up-left of the pointer, kept on screen.
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        var origin = NSPoint(x: mouse.x - 24, y: mouse.y - size.height + 24)
        if let visible = screen?.visibleFrame {
            origin.x = min(max(origin.x, visible.minX + 8), visible.maxX - size.width - 8)
            origin.y = min(max(origin.y, visible.minY + 8), visible.maxY - size.height - 8)
        }
        panel.setFrameOrigin(origin)

        self.panel = panel
        panel.makeKeyAndOrderFront(nil)
        watchForClicksElsewhere(than: panel)
    }

    /// A click outside the picker dismisses it, as it would a menu. The global monitor sees
    /// clicks in other apps, the local one clicks in our own windows (Settings).
    private func watchForClicksElsewhere(than panel: NSPanel) {
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        let global = NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] _ in
            self?.finish(.clickedAway)
        }
        let local = NSEvent.addLocalMonitorForEvents(matching: clicks) { [weak self, weak panel] event in
            if event.window !== panel { self?.finish(.clickedAway) }
            return event
        }
        clickMonitors = [global, local].compactMap { $0 }
    }

    private func handleKey(_ event: NSEvent, model: PickerModel) -> Bool {
        let mods = event.modifierFlags.intersection([.command, .option, .control])
        if mods == .command {
            if event.charactersIgnoringModifiers == "c" {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(model.url.absoluteString, forType: .string)
                finish(.copied)
                return true
            }
            return false
        }
        switch event.keyCode {
        case 49 where model.canRemember && mods.isEmpty: model.remember.toggle()  // space
        case 53: finish(.cancelled)  // esc
        case 36, 76: model.pick(model.selected)  // return, enter
        case 125, 48: model.move(1)  // down, tab
        case 126: model.move(-1)  // up
        default:
            guard let ch = event.charactersIgnoringModifiers, let n = Int(ch), n >= 1 else { return false }
            model.pick(n - 1)
        }
        return true
    }

    private func finish(_ outcome: PickerOutcome) {
        guard let panel else { return }
        self.panel = nil
        clickMonitors.forEach(NSEvent.removeMonitor)
        clickMonitors = []
        panel.orderOut(nil)
        let done = completion
        completion = nil
        done?(outcome)
    }
}
