import Cocoa
import SwiftUI
import Combine

class OverlayWindowController: NSObject {
    private var window: NSWindow?
    private let cameraManager: CameraManager
    private let recorderEngine: RecorderEngine
    private var cancellables = Set<AnyCancellable>()
    private var isUpdatingPosition = false
    
    init(cameraManager: CameraManager, recorderEngine: RecorderEngine) {
        self.cameraManager = cameraManager
        self.recorderEngine = recorderEngine
        super.init()
        
        // Observe scale changes
        recorderEngine.$cameraOverlayScale
            .sink { [weak self] scale in
                self?.updateWindowSize(scale: scale)
            }
            .store(in: &cancellables)
        
        // Observe position changes
        recorderEngine.$cameraOverlayPosition
            .sink { [weak self] position in
                self?.updateWindowPosition(position: position)
            }
            .store(in: &cancellables)
    }
    
    private func setupWindow() {
        if window != nil { return }
        
        // Non-activating panel so it can float over other apps' full-screen
        // spaces (a plain NSWindow can't while we're a regular Dock app).
        let window = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 300),
            styleMask: [.borderless, .resizable, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        window.isFloatingPanel = true
        window.hidesOnDeactivate = false
        
        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = .statusBar
        window.hasShadow = false
        window.ignoresMouseEvents = false // Allow dragging the camera
        window.isMovableByWindowBackground = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        
        // Wrap the SwiftUI preview in a container that takes every click and
        // turns it into a window drag, so the whole image is a drag handle.
        let hosting = NSHostingView(rootView: CameraPreviewView(cameraManager: cameraManager))
        let container = DragContainerView(frame: window.contentRect(forFrameRect: window.frame))
        hosting.frame = container.bounds
        hosting.autoresizingMask = [.width, .height]
        container.addSubview(hosting)
        window.contentView = container
        
        self.window = window
        
        // Observe window move to update position
        NotificationCenter.default.addObserver(self, selector: #selector(windowDidMove(_:)), name: NSWindow.didMoveNotification, object: window)
        
        // Apply initial scale and position
        updateWindowSize(scale: recorderEngine.cameraOverlayScale)
        updateWindowPosition(position: recorderEngine.cameraOverlayPosition)
    }
    
    func show() {
        if window == nil {
            setupWindow()
        }
        window?.orderFront(nil)
        cameraManager.start()
    }
    
    func hide() {
        window?.orderOut(nil)
        cameraManager.stop()
    }
    
    private func updateWindowSize(scale: CGFloat) {
        guard let window = window else { return }
        let baseSize: CGFloat = 800
        let size = baseSize * scale
        let currentOrigin = window.frame.origin
        // Keep the origin (bottom-left) or center?
        // Usually resizing keeps top-left or center.
        // Let's keep the center of the window if possible, or just the origin.
        // Since it's draggable, keeping origin is safest.
        window.setFrame(NSRect(origin: currentOrigin, size: NSSize(width: size, height: size)), display: true)
    }
    
    private func updateWindowPosition(position: CGPoint) {
        guard let window = window else { return }
        // windowDidMove publishes the window's own origin back to us. Don't
        // re-apply it, or we fight the system's live drag (which made the
        // window jump relative to the cursor when crossing screens).
        guard window.frame.origin != position else { return }
        isUpdatingPosition = true
        window.setFrameOrigin(position)
        DispatchQueue.main.async {
            self.isUpdatingPosition = false
        }
    }
    
    @objc private func windowDidMove(_ notification: Notification) {
        if isUpdatingPosition { return }
        guard let window = notification.object as? NSWindow else { return }
        recorderEngine.cameraOverlayPosition = window.frame.origin
    }
}

/// Content view for the camera overlay: swallows all clicks (so SwiftUI never
/// sees them) and drags the window from wherever the user clicked. The drag is
/// done by hand in global screen coordinates so the grab point stays under the
/// cursor, including when crossing between displays.
final class DragContainerView: NSView {
    private var windowDrag = ManualWindowDrag()
    
    override func hitTest(_ point: NSPoint) -> NSView? {
        // `point` is in the superview's coordinate system.
        frame.contains(point) ? self : nil
    }
    
    // The overlay is never the key window, so accept the first click.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    
    override func mouseDown(with event: NSEvent) {
        if let window { windowDrag.begin(window) }
    }
    
    override func mouseDragged(with event: NSEvent) {
        if let window { windowDrag.drag(window) }
    }
    
    override func mouseUp(with event: NSEvent) {
        windowDrag.end()
    }
    
    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }
}
