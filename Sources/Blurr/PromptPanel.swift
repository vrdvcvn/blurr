import AppKit
import BlurrCore
import SwiftUI

/// A click-through bubble. During setup it sits at the edge the head is turning toward, so it stays readable.
@MainActor
final class PromptPanel {
    enum Placement: Equatable {
        /// Small, below the menu bar icon.
        case underIcon(NSRect?)
        /// Large, in the middle of the screen or against one of its edges.
        case center
        case edge(Direction)

        var isLarge: Bool {
            if case .underIcon = self { false } else { true }
        }
    }

    private final class Model: ObservableObject {
        @Published var text = ""
        @Published var progress: Double?
        @Published var large = false
    }

    private struct Bubble: View {
        @ObservedObject var model: Model

        var body: some View {
            VStack(spacing: model.large ? 18 : 8) {
                Text(model.text)
                    .font(model.large ? .system(size: 22, weight: .semibold) : .system(size: 13, weight: .medium))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if let progress = model.progress {
                    ProgressView(value: progress).tint(AnglesView.green)
                }
            }
            .padding(model.large ? 28 : 12)
            .frame(width: model.large ? 360 : 250)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        }
    }

    private let model = Model()
    private var panel: NSPanel?
    private var shown: (text: String, progress: Double?, placement: Placement)?
    private var flashTimer: Timer?
    private var flashing: Bool { flashTimer != nil }

    func show(_ text: String, progress: Double, at placement: Placement) {
        guard !flashing else { return }
        present(text, progress: progress, at: placement)
    }

    /// Shows a short confirmation that removes itself.
    func flash(_ text: String, at placement: Placement, for seconds: Double = 1.5, progress: Double? = 1) {
        flashTimer?.invalidate()
        present(text, progress: progress, at: placement)
        let timer = Timer(timeInterval: seconds, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.flashTimer = nil
                self?.hide()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        flashTimer = timer
    }

    func hide() {
        guard !flashing, shown != nil else { return }
        shown = nil
        panel?.close()
        panel = nil
    }

    private func present(_ text: String, progress: Double?, at placement: Placement) {
        if let shown, shown.text == text, shown.progress == progress, shown.placement == placement { return }
        shown = (text, progress, placement)
        model.text = text
        model.progress = progress
        model.large = placement.isLarge

        let window = panel ?? makePanel()
        panel = window
        guard let content = window.contentView else { return }
        content.layoutSubtreeIfNeeded()
        let size = content.fittingSize
        window.setFrame(NSRect(origin: origin(for: placement, size: size), size: size), display: true)
        window.orderFrontRegardless()
    }

    private func origin(for placement: Placement, size: NSSize) -> NSPoint {
        let screen = NSScreen.main?.visibleFrame ?? .zero
        let margin = 24.0
        var point = NSPoint(x: screen.midX - size.width / 2, y: screen.midY - size.height / 2)
        switch placement {
        case .center:
            break
        case .underIcon(let icon):
            let x = icon.map { $0.midX - size.width / 2 } ?? point.x
            point = NSPoint(x: min(max(x, screen.minX + 8), screen.maxX - size.width - 8),
                            y: (icon?.minY ?? screen.maxY) - size.height - 6)
        case .edge(.left):
            point.x = screen.minX + margin
        case .edge(.right):
            point.x = screen.maxX - size.width - margin
        case .edge(.up):
            point.y = screen.maxY - size.height - margin
        case .edge(.down):
            point.y = screen.minY + margin
        }
        return point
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
