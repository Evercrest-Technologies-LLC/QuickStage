import AppKit

/// Whether a display is showing a full screen app right now. macOS has no public way to ask,
/// so this reads the kind of the display's current Space.
@MainActor
enum FullScreen {
    private typealias Connection = @convention(c) () -> Int32
    private typealias Spaces = @convention(c) (Int32) -> Unmanaged<CFArray>?
    private static let calls: (Connection, Spaces)? = {
        guard let h = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight", RTLD_LAZY),
              let a = dlsym(h, "SLSMainConnectionID"), let b = dlsym(h, "SLSCopyManagedDisplaySpaces") else { return nil }
        return (unsafeBitCast(a, to: Connection.self), unsafeBitCast(b, to: Spaces.self))
    }()

    static func on(_ screen: NSScreen) -> Bool {
        guard let (connection, spaces) = calls, let list = spaces(connection())?.takeRetainedValue() as? [[String: Any]] else { return false }
        let id = CGDisplayCreateUUIDFromDisplayID(screen.displayID).flatMap { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String? }
        return isFull(list, display: id)
    }

    /// With one set of Spaces for all displays, macOS lists a single display called "Main".
    static func isFull(_ list: [[String: Any]], display: String?) -> Bool {
        let mine = list.first { $0["Display Identifier"] as? String == display } ?? list.first { $0["Display Identifier"] as? String == "Main" }
        return ((mine?["Current Space"] as? [String: Any])?["type"] as? NSNumber)?.intValue == 4
    }
}
