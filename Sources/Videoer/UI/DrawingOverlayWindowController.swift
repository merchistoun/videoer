import Cocoa
import SwiftUI

class DrawingOverlayWindowController: NSObject {
    private var window: NSWindow?
    private let inputMonitor: InputMonitor
    
    init(inputMonitor: InputMonitor) {
        self.inputMonitor = inputMonitor
        super.init()
        setupWindow()
    }
    
    private func setupWindow() {
        guard let screen = NSScreen.main else { return }
        
        let window = NSWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        
        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = .floating
        window.hasShadow = false
        window.ignoresMouseEvents = true // Click-through
        
        // Ensure it covers the screen even with menu bar?
        // .borderless usually covers everything if frame is set.
        // But we need to handle coordinate flipping if necessary.
        // SwiftUI handles layout from top-left of window.
        // NSWindow (0,0) is bottom-left of screen.
        
        // Let's set the frame to screen.frame
        window.setFrame(screen.frame, display: true)
        
        let view = DrawingOverlayView(inputMonitor: inputMonitor)
        window.contentView = NSHostingView(rootView: view)
        
        self.window = window
    }
    
    func show() {
        window?.orderFront(nil)
        inputMonitor.start()
    }
    
    func hide() {
        window?.orderOut(nil)
        inputMonitor.stop()
    }
}
