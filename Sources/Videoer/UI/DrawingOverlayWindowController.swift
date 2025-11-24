import Cocoa
import SwiftUI
import Combine
@preconcurrency import ScreenCaptureKit

class DrawingNSView: NSView {
    var monitor: InputMonitor?
    
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        
        guard let monitor = monitor, monitor.isShiftHeld, !monitor.drawingPaths.isEmpty else { return }
        
        // Draw all paths
        NSColor(monitor.drawingColor).setStroke()
        
        for pathPoints in monitor.drawingPaths {
            let path = NSBezierPath()
            path.lineWidth = 10
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            
            for (index, point) in pathPoints.enumerated() {
                let localPoint = convertToLocalPoint(point)
                if index == 0 {
                    path.move(to: localPoint)
                } else {
                    path.line(to: localPoint)
                }
            }
            path.stroke()
        }
    }
    
    private func convertToLocalPoint(_ point: CGPoint) -> CGPoint {
        guard let window = self.window else { return point }
        let screenFrame = window.screen?.frame ?? NSScreen.main?.frame ?? .zero
        let localX = point.x - screenFrame.minX
        let localYFromBottom = point.y - screenFrame.minY
        let flippedY = screenFrame.height - localYFromBottom
        return CGPoint(x: localX, y: flippedY)
    }
}

class DrawingOverlayWindowController: NSObject {
    private var window: NSWindow?
    private let inputMonitor: InputMonitor
    private let displayProvider: () -> SCDisplay?
    private var cancellables: Set<AnyCancellable> = []
    private weak var drawingView: DrawingNSView?
    
    init(inputMonitor: InputMonitor, displayProvider: @escaping () -> SCDisplay?) {
        self.inputMonitor = inputMonitor
        self.displayProvider = displayProvider
        super.init()
        setupWindow()
    }
    
    private func setupWindow() {
        let window = NSWindow(
            contentRect: .zero,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        
        window.isOpaque = false
        window.backgroundColor = .clear // Transparent background
        window.level = .statusBar // Above menu bar
        window.hasShadow = false
        
        // Ensure overlay appears on all spaces and full‑screen apps
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        
        // Test: simple window background without NSHostingView
        let drawingView = DrawingNSView(frame: NSRect(x: 0, y: 0, width: 100, height: 100)) // Frame will be set by window
        drawingView.autoresizingMask = [.width, .height]
        drawingView.monitor = inputMonitor
        window.contentView = drawingView
        self.drawingView = drawingView
        
        inputMonitor.redrawCallback = { [weak self] in
            self?.drawingView?.setNeedsDisplay(self?.drawingView?.bounds ?? .zero)
        }
        
        // Redraw when color changes
        inputMonitor.$drawingColor
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.drawingView?.setNeedsDisplay(self?.drawingView?.bounds ?? .zero)
            }
            .store(in: &cancellables)
        
        // Toggle passthrough based on Shift state
        inputMonitor.$isShiftHeld
            .receive(on: DispatchQueue.main)
            .sink { [weak window] isHeld in
                window?.ignoresMouseEvents = !isHeld
            }
            .store(in: &cancellables)
        
        // Make window visible when Shift is held (but don't make key)
        inputMonitor.$isShiftHeld
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isHeld in
                if isHeld {
                    self?.window?.orderFront(nil)
                    print("🎨 OVERLAY: Shift held, window ordered front")
                }
            }
            .store(in: &cancellables)
        
        self.window = window
        updateFrame()
    }
    
    func show() {
        DispatchQueue.main.async { [weak self] in
            guard let self, let window = self.window else { return }
            NSApp.activate(ignoringOtherApps: true)
            self.updateFrame()
            window.orderFrontRegardless()
            // Don't make key to avoid interfering with other windows
            print("🎨 OVERLAY: Window shown and ordered front")
        }
        inputMonitor.start()
    }
    
    func hide() {
        DispatchQueue.main.async { [weak self] in
            self?.window?.orderOut(nil)
        }
        inputMonitor.stop()
    }
    
    func updateFrame() {
        DispatchQueue.main.async { [weak self] in
            guard let self, let window = self.window else { return }
            let screen = self.targetScreen() ?? NSScreen.main
            if let screen = screen {
                window.setFrame(screen.frame, display: true)
                
                // Update tracking area for the new frame (not needed for NSView)
            }
        }
    }
    
    func startInputMonitor() {
        inputMonitor.start()
    }
    
    func stopInputMonitor() {
        inputMonitor.stop()
    }
    
    private func targetScreen() -> NSScreen? {
        guard let displayID = displayProvider()?.displayID else { return nil }
        return NSScreen.screens.first { screen in
            if let screenNumber = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID {
                return screenNumber == displayID
            }
            return false
        }
    }
}
