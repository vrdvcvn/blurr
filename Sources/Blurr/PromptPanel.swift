import AppKit
import SwiftUI

/// A small click-through bubble: under the menu bar icon, or large in the middle of the screen.
@MainActor
final class PromptPanel {
    private final class Model: ObservableObject {
        @Published var text = ""
        @Published var progress = 0.0
        @Published var large = false
    }

    private struct Bubble: View {
        @ObservedObject var model: Model

        var body: some View {
            VStack(spacing: model.large ? 18 : 8) {
                Text(model.text)
                    .font(model.large ? .system(size: 26, weight: .semibold) : .system(size: 13, weight: .medium))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                ProgressView(value: model.progress).tint(AnglesView.green)
            }
            .padding(model.large ? 28 : 12)
            .frame(width: model.large ? 520 : 250)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        }
    }

    private let model = Model()
    private var panel: NSPanel?
    private var shown: (text: String, progress: Double, large: Bool)?
    private var flashing = false

    /// `anchor` is the menu bar icon in screen coordinates; nil shows the large centred prompt.
    func show(_ text: String, progress: Double, under anchor: NSRect?) {
        guard !flashing else { return }
        present(text, progress: progress, under: anchor)
    }

    /// Shows a short confirmation that removes itself.
    func flash(_ text: String) {
        present(text, progress: 1, under: nil)
        flashing = true
        let timer = Timer(timeInterval: 1.5, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.flashing = false
                self?.hide()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
    }

    func hide() {
        guard !flashing, shown != nil else { return }
        shown = nil
        panel?.close()
        panel = nil
    }

    private func present(_ text: String, progress: Double, under anchor: NSRect?) {
        let large = anchor == nil
        if let shown, shown == (text, progress, large) { return }
        shown = (text, progress, large)
        model.text = text
        model.progress = progress
        model.large = large

        let window = panel ?? makePanel()
        panel = window
        guard let content = window.contentView else { return }
        content.layoutSubtreeIfNeeded()
        let size = content.fittingSize
        let screen = NSScreen.main?.visibleFrame ?? .zero
        var origin = NSPoint(x: screen.midX - size.width / 2, y: screen.midY - size.height / 2)
        if let anchor {
            let x = min(max(anchor.midX - size.width / 2, screen.minX + 8), screen.maxX - size.width - 8)
            origin = NSPoint(x: x, y: anchor.minY - size.height - 6)
        }
        window.setFrame(NSRect(origin: origin, size: size), display: true)
        window.orderFrontRegardless()
    }

    private func makePanel() -> NSPanel {
        let window = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                             backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.ignoresMouseEvents = true
        window.hidesOnDeactivate = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.contentView = NSHostingView(rootView: Bubble(model: model))
        return window
    }
}
