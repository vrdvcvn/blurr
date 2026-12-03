import AppKit

/// Undocumented window-server blur. Every call can fail, so callers need a fallback.
enum PrivateBlur {
    private typealias ConnectionFn = @convention(c) () -> Int32
    private typealias SetRadiusFn = @convention(c) (Int32, Int, Int32) -> Int32

    private static func symbol<T>(_ name: String, as type: T.Type) -> T? {
        guard let pointer = dlsym(UnsafeMutableRawPointer(bitPattern: -2), name) else { return nil }
        return unsafeBitCast(pointer, to: type)
    }

    private static let connection = symbol("CGSDefaultConnectionForThread", as: ConnectionFn.self)
    private static let setRadius = symbol("CGSSetWindowBackgroundBlurRadius", as: SetRadiusFn.self)

    static var isAvailable: Bool { connection != nil && setRadius != nil }

    /// The window must be on screen, non-opaque, with a nearly clear background.
    @MainActor
    static func apply(radius: Int, to window: NSWindow) -> Bool {
        guard let connection, let setRadius, window.windowNumber > 0 else { return false }
        return setRadius(connection(), window.windowNumber, Int32(max(0, radius))) == 0
    }
}
