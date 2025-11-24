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
        
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 300),
            styleMask: [.borderless, .resizable],
            backing: .buffered,
            defer: false
        )
        
        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = .statusBar
        window.hasShadow = false
        window.ignoresMouseEvents = false // Allow dragging the camera
        window.isMovableByWindowBackground = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        
        let view = CameraPreviewView(cameraManager: cameraManager)
        window.contentView = NSHostingView(rootView: view)
        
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
