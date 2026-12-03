// Temporary hardware checks. Deleted once the real app exists.
import AppKit
import CoreMotion

@MainActor
final class MotionProbe: NSObject, CMHeadphoneMotionManagerDelegate {
    private let manager = CMHeadphoneMotionManager()
    private let log: FileHandle
    private let label = NSTextField(wrappingLabelWithString: "Waiting for AirPods motion. Allow access if asked.")
    private var window: NSWindow?
    private var firstSample: TimeInterval?
    private var lastLogged: TimeInterval = 0
    private var count = 0
    private var step = ""
    private let launched = ProcessInfo.processInfo.systemUptime

    private let steps: [(Double, String)] = [
        (10, "Face the screen and hold still"),
        (10, "Turn your head LEFT and hold"),
        (6, "Face the screen"),
        (10, "Look UP and hold"),
        (6, "Face the screen"),
        (10, "Tilt your head to your LEFT shoulder"),
        (6, "Face the screen"),
        (15, "Put both AirPods in the case"),
    ]

    init?(path: String) {
        FileManager.default.createFile(atPath: path, contents: nil)
        guard let handle = FileHandle(forWritingAtPath: path) else { return nil }
        log = handle
        super.init()
    }

    private func write(_ line: String) {
        let t = ProcessInfo.processInfo.systemUptime - launched
        log.write(Data(String(format: "%7.2f %@\n", t, line).utf8))
    }

    func start() {
        showWindow()
        write("authorization=\(CMHeadphoneMotionManager.authorizationStatus().rawValue) available=\(manager.isDeviceMotionAvailable)")
        manager.delegate = self
        manager.startConnectionStatusUpdates()
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, error in
            MainActor.assumeIsolated { self?.receive(motion, error) }
        }
        Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.advance() }
        }
    }

    nonisolated func headphoneMotionManagerDidConnect(_ manager: CMHeadphoneMotionManager) {
        MainActor.assumeIsolated { write("CALLBACK connect") }
    }

    nonisolated func headphoneMotionManagerDidDisconnect(_ manager: CMHeadphoneMotionManager) {
        MainActor.assumeIsolated { write("CALLBACK disconnect") }
    }

    private func receive(_ motion: CMDeviceMotion?, _ error: Error?) {
        if let error { write("error \(error.localizedDescription)") }
        guard let motion else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if firstSample == nil { firstSample = now }
        count += 1
        guard now - lastLogged >= 0.25 else { return }
        lastLogged = now
        let q = motion.attitude.quaternion
        let d = 180 / Double.pi
        write(String(format: "sample n=%d q=%.5f,%.5f,%.5f,%.5f ypr=%.1f,%.1f,%.1f step=%@",
                     count, q.x, q.y, q.z, q.w,
                     motion.attitude.yaw * d, motion.attitude.pitch * d, motion.attitude.roll * d, step))
    }

    private func advance() {
        let now = ProcessInfo.processInfo.systemUptime
        guard let first = firstSample else {
            if now - launched > 60 { finish("no samples within 60 s, authorization=\(CMHeadphoneMotionManager.authorizationStatus().rawValue)") }
            return
        }
        var end = first
        for (duration, text) in steps {
            end += duration
            if now < end {
                if step != text { step = text; write("STEP \(text)") }
                label.stringValue = "\(text)\n\(Int(end - now) + 1)"
                return
            }
        }
        finish("done, samples=\(count), seconds=\(Int(now - first))")
    }

    private func finish(_ summary: String) {
        write(summary)
        NSApp.terminate(nil)
    }

    private func showWindow() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 220),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.title = "Blurr motion check"
        label.font = .systemFont(ofSize: 28, weight: .semibold)
        label.alignment = .center
        label.frame = NSRect(x: 20, y: 40, width: 600, height: 130)
        window.contentView?.addSubview(label)
        window.center()
        window.level = .floating
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = window
    }
}
