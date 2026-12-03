import BlurrCore
import SwiftUI

/// What the angle window shows. The app controller keeps it current while the window is open.
@MainActor
final class AnglesModel: ObservableObject {
    struct State: Equatable {
        var angles = AngleSettings.defaults
        var monitor = MonitorSide.none
        /// Whole degrees, so the window only redraws when the dot would visibly move.
        var head: HeadPose?
        var capturing: Direction?
        var captureProgress = 0.0
    }

    @Published var state = State()
}

struct AnglesView: View {
    @ObservedObject var model: AnglesModel
    let controller: AppController

    static let green = Color(red: 0.11, green: 0.62, blue: 0.46)

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("How private?").font(.callout).foregroundStyle(.secondary)
                Picker("How private?", selection: Binding(
                    get: { AnglePreset.matching(model.state.angles, monitor: model.state.monitor) },
                    set: { if let preset = $0 { controller.setPreset(preset) } })) {
                    Text("Strict").tag(AnglePreset?.some(.strict))
                    Text("Normal").tag(AnglePreset?.some(.normal))
                    Text("Relaxed").tag(AnglePreset?.some(.relaxed))
                }
                .pickerStyle(.segmented).labelsHidden()
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Second monitor").font(.callout).foregroundStyle(.secondary)
                Picker("Second monitor", selection: Binding(
                    get: { model.state.monitor },
                    set: { controller.setMonitor($0) })) {
                    Text("None").tag(MonitorSide.none)
                    Text("On the left").tag(MonitorSide.left)
                    Text("On the right").tag(MonitorSide.right)
                }
                .pickerStyle(.segmented).labelsHidden()
            }
            row("Left", .left)
            row("Right", .right)
            row("Up", .up)
            row("Down", .down)
            Text(footnote).font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .frame(width: 460)
    }

    private var footnote: String {
        model.state.head == nil
            ? "Turn Blurr on with your AirPods in to see your head position and to set angles by looking."
            : "Hollow handle: blur starts. Solid handle: fully hidden. Orange dot: your head now."
    }

    private func row(_ name: String, _ direction: Direction) -> some View {
        let range = model.state.angles[direction]
        let capturing = model.state.capturing == direction
        return HStack(alignment: .top, spacing: 12) {
            Text(name).frame(width: 40, height: 18, alignment: .leading)
            VStack(spacing: 6) {
                RangeBar(range: range, head: model.state.head.map { direction.amount(of: $0) }) { edit in
                    controller.editAngle(direction, edit)
                }
                if capturing && model.state.captureProgress > 0 {
                    ProgressView(value: model.state.captureProgress).tint(Self.green)
                } else {
                    Text(capturing ? "Turn \(name.lowercased()) to where it should be hidden, then hold"
                                   : "Clear to \(Int(range.start))°, hidden at \(Int(range.full))°")
                        .font(.caption).foregroundStyle(.secondary)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            Button(capturing ? "Cancel" : "Set by looking") {
                if capturing { controller.cancelCapture() } else { controller.startCapture(direction) }
            }
            .controlSize(.small)
            .frame(width: 104, height: 18)
            .disabled(model.state.head == nil)
        }
    }
}

/// A 0 to 120 degree bar with a handle for where blur starts and one for where it is complete.
private struct RangeBar: View {
    private static let limit = 120.0
    let range: AngleRange
    let head: Double?
    let edit: ((inout AngleRange) -> Void) -> Void

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.12)).frame(height: 8)
                Rectangle().fill(AnglesView.green.opacity(0.4))
                    .frame(width: x(range.full, in: width) - x(range.start, in: width), height: 8).offset(x: x(range.start, in: width))
                Rectangle().fill(AnglesView.green)
                    .frame(width: width - x(range.full, in: width), height: 8).offset(x: x(range.full, in: width))
                if let head, head > 0 {
                    Circle().fill(Color.orange).frame(width: 8, height: 8).offset(x: x(head, in: width) - 4)
                }
                handle(solid: false, at: x(range.start, in: width), width: width) { value, r in r.setStart(value) }
                handle(solid: true, at: x(range.full, in: width), width: width) { value, r in r.setFull(value) }
            }
            .frame(height: geometry.size.height)
            .coordinateSpace(name: "bar")
        }
        .frame(height: 18)
    }

    private func x(_ degrees: Double, in width: CGFloat) -> CGFloat {
        width * CGFloat(min(Self.limit, max(0, degrees)) / Self.limit)
    }

    private func handle(solid: Bool, at position: CGFloat, width: CGFloat,
                        apply: @escaping (Double, inout AngleRange) -> Void) -> some View {
        Circle()
            .fill(solid ? AnglesView.green : Color(nsColor: .windowBackgroundColor))
            .overlay(Circle().stroke(solid ? Color.white.opacity(0.8) : AnglesView.green, lineWidth: 2))
            .frame(width: 16, height: 16)
            .contentShape(Circle().inset(by: -4))
            .offset(x: position - 8)
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("bar")).onChanged { drag in
                let value = (Double(drag.location.x / width) * Self.limit / 5).rounded() * 5
                edit { apply(value, &$0) }
            })
            .accessibilityLabel(solid ? "Fully hidden angle" : "Blur start angle")
    }
}

/// The window that holds the view. It exists only while open.
@MainActor
final class AnglesWindow: NSObject, NSWindowDelegate {
    let model = AnglesModel()
    private var window: NSWindow?
    var onClose: (() -> Void)?

    var isOpen: Bool { window != nil }

    func show(controller: AppController) {
        if window == nil {
            let created = NSWindow(contentViewController: NSHostingController(
                rootView: AnglesView(model: model, controller: controller)))
            created.title = "Blurr Angles"
            created.styleMask = [.titled, .closable]
            created.isReleasedWhenClosed = false
            created.level = .floating
            created.delegate = self
            created.center()
            window = created
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
        onClose?()
    }
}
