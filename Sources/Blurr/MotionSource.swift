import BlurrCore
import CoreMotion

/// Head motion from the AirPods. Nothing is requested until a setter turns it on.
@MainActor
final class MotionSource: NSObject, CMHeadphoneMotionManagerDelegate {
    var onSample: ((Quaternion, TimeInterval) -> Void)?
    var onConnection: ((Bool) -> Void)?
    var onError: (() -> Void)?

    private let manager = CMHeadphoneMotionManager()
    private var wantsConnection = false
    private var wantsMotion = false

    var isDenied: Bool {
        let status = CMHeadphoneMotionManager.authorizationStatus()
        return status == .denied || status == .restricted
    }

    override init() {
        super.init()
        manager.delegate = self
    }

    func setConnectionUpdates(_ on: Bool) {
        guard on != wantsConnection else { return }
        wantsConnection = on
        if on { manager.startConnectionStatusUpdates() } else { manager.stopConnectionStatusUpdates() }
    }

    func setMotionUpdates(_ on: Bool) {
        guard on != wantsMotion else { return }
        wantsMotion = on
        guard on else {
            manager.stopDeviceMotionUpdates()
            return
        }
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, error in
            MainActor.assumeIsolated {
                guard let self, self.wantsMotion else { return }
                if error != nil { self.onError?() }
                guard let q = motion?.attitude.quaternion else { return }
                self.onSample?(Quaternion(x: q.x, y: q.y, z: q.z, w: q.w), ProcessInfo.processInfo.systemUptime)
            }
        }
    }

    nonisolated func headphoneMotionManagerDidConnect(_ manager: CMHeadphoneMotionManager) {
        DispatchQueue.main.async { MainActor.assumeIsolated { self.onConnection?(true) } }
    }

    nonisolated func headphoneMotionManagerDidDisconnect(_ manager: CMHeadphoneMotionManager) {
        DispatchQueue.main.async { MainActor.assumeIsolated { self.onConnection?(false) } }
    }
}
