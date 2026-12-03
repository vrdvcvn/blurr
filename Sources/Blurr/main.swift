import AppKit

MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let args = CommandLine.arguments
    if let i = args.firstIndex(of: "--probe-motion"), args.count > i + 1, let probe = MotionProbe(path: args[i + 1]) {
        DispatchQueue.main.async { probe.start() }
        withExtendedLifetime(probe) { app.run() }
    } else if let i = args.firstIndex(of: "--probe-blur"), args.count > i + 1 {
        let probe = BlurProbe(logPath: args[i + 1])
        DispatchQueue.main.async { probe.start() }
        withExtendedLifetime(probe) { app.run() }
    } else {
        print("Blurr")
    }
}
