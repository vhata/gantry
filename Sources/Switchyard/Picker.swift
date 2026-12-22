import AppKit
import SwiftUI

final class PickerModel: ObservableObject {
    let url: URL
    let options: [BrowserOption]
    @Published var selected = 0
    var onPick: (BrowserOption) -> Void = { _ in }

    init(url: URL, options: [BrowserOption]) {
        self.url = url
        self.options = options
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
            }
            .padding(.horizontal, 8).padding(.top, 2)

            Divider().padding(.vertical, 4)

            ForEach(Array(model.options.enumerated()), id: \.element.id) { index, option in
                let isSelected = index == model.selected
                HStack(spacing: 8) {
                    Image(nsImage: option.icon).resizable().frame(width: 24, height: 24)
                    Text(option.name).lineLimit(1)
                    Spacer(minLength: 12)
                    if index < 9 {
                        Text("\(index + 1)").font(.caption.monospacedDigit())
                            .foregroundStyle(isSelected ? Color.white.opacity(0.8) : Color.secondary)
                    }
                }
                .padding(.horizontal, 8).padding(.vertical, 5)
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .background(isSelected ? Color.accentColor : Color.clear,
                            in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .contentShape(Rectangle())
                .onHover { if $0 { model.selected = index } }
                .onTapGesture { model.pick(index) }
            }

            Divider().padding(.vertical, 4)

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

/// Shows a small floating chooser at the mouse pointer.
final class PickerController: NSObject, NSWindowDelegate {
    private var panel: PickerPanel?
    private var completion: ((BrowserOption?) -> Void)?

    var isShowing: Bool { panel != nil }

    func show(url: URL, options: [BrowserOption], completion: @escaping (BrowserOption?) -> Void) {
        finish(nil)
        self.completion = completion

        let model = PickerModel(url: url, options: options)
        model.onPick = { [weak self] option in self?.finish(option) }

        let host = NSHostingView(rootView: PickerView(model: model))
        let size = host.fittingSize
        let panel = PickerPanel(contentRect: NSRect(origin: .zero, size: size),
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
        panel.delegate = self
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
    }

    private func handleKey(_ event: NSEvent, model: PickerModel) -> Bool {
        let mods = event.modifierFlags.intersection([.command, .option, .control])
        if mods == .command {
            if event.charactersIgnoringModifiers == "c" {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(model.url.absoluteString, forType: .string)
                finish(nil)
                return true
            }
            return false
        }
        switch event.keyCode {
        case 53: finish(nil)                       // esc
        case 36, 76: model.pick(model.selected)    // return, enter
        case 125, 48: model.move(1)                // down, tab
        case 126: model.move(-1)                   // up
        default:
            guard let ch = event.charactersIgnoringModifiers, let n = Int(ch), n >= 1 else { return false }
            model.pick(n - 1)
        }
        return true
    }

    private func finish(_ option: BrowserOption?) {
        guard let panel else { return }
        self.panel = nil
        panel.delegate = nil
        panel.orderOut(nil)
        let done = completion
        completion = nil
        done?(option)
    }

    func windowDidResignKey(_ notification: Notification) {
        finish(nil)
    }
}
