import Cocoa

/// Moves a window by hand, following the cursor in global screen coordinates.
///
/// Used instead of the system window drag (title bar, `performDrag`,
/// `isMovableByWindowBackground`), which on macOS 27 logs "Window move
/// completed without beginning" and makes windows jump away from the cursor
/// when dragged between displays.
struct ManualWindowDrag {
    /// Cursor position minus window origin at mouse-down.
    private var grabOffset: CGPoint?

    var isDragging: Bool { grabOffset != nil }

    mutating func begin(_ window: NSWindow) {
        let mouse = NSEvent.mouseLocation
        grabOffset = CGPoint(x: mouse.x - window.frame.minX, y: mouse.y - window.frame.minY)
        NSCursor.closedHand.push()
    }

    func drag(_ window: NSWindow) {
        guard let grabOffset else { return }
        let mouse = NSEvent.mouseLocation
        window.setFrameOrigin(CGPoint(x: mouse.x - grabOffset.x, y: mouse.y - grabOffset.y))
    }

    mutating func end() {
        if grabOffset != nil { NSCursor.pop() }
        grabOffset = nil
    }
}
