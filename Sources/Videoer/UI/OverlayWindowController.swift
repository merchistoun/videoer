import Cocoa
import SwiftUI

class OverlayWindowController: NSObject {
    private var window: NSWindow?
    private let cameraManager: CameraManager
    
    init(cameraManager: CameraManager) {
        self.cameraManager = cameraManager
        super.init()
        setupWindow()
    }
    
    private func setupWindow() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 300),
            styleMask: [.borderless, .resizable],
            backing: .buffered,
            defer: false
        )
        
        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = .floating
        window.hasShadow = false
        window.ignoresMouseEvents = false // Allow dragging the camera
        
        let view = CameraPreviewView(cameraManager: cameraManager)
        window.contentView = NSHostingView(rootView: view)
        
        // Position in bottom right
        if let screen = NSScreen.main {
            let frame = screen.visibleFrame
            window.setFrameOrigin(NSPoint(x: frame.maxX - 320, y: frame.minY + 20))
        }
        
        self.window = window
    }
    
    func show() {
        window?.orderFront(nil)
        cameraManager.start()
    }
    
    func hide() {
        window?.orderOut(nil)
        cameraManager.stop()
    }
}
