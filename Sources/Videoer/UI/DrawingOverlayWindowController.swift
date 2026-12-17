import Cocoa
import Combine

/// Draws the current paths. One of these lives in each per-screen overlay window.
class DrawingNSView: NSView {
    var monitor: InputMonitor?

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        guard let monitor = monitor, monitor.isShiftHeld, !monitor.drawingPaths.isEmpty else { return }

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
                    // A single click still shows a dot.
                    path.line(to: localPoint)
                } else {
                    path.line(to: localPoint)
                }
            }
            path.stroke()
        }
    }

    /// Converts a CGEvent location (global, origin at the top-left of the
    /// primary display, y down) into this view's coordinates (y up).
    private func convertToLocalPoint(_ point: CGPoint) -> CGPoint {
        guard let window = self.window else { return point }
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        let cocoaGlobal = CGPoint(x: point.x, y: primaryHeight - point.y)
        return CGPoint(x: cocoaGlobal.x - window.frame.minX,
                       y: cocoaGlobal.y - window.frame.minY)
    }
}

/// Manages a transparent, click-through drawing window on every screen.
class DrawingOverlayWindowController: NSObject {
    private var windows: [NSWindow] = []
    private let inputMonitor: InputMonitor
    private var cancellables: Set<AnyCancellable> = []
    private var isShown = false

    init(inputMonitor: InputMonitor) {
        self.inputMonitor = inputMonitor
        super.init()

        inputMonitor.redrawCallback = { [weak self] in
            self?.redrawAll()
        }

        // Redraw when color changes
        inputMonitor.$drawingColor
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.redrawAll() }
            .store(in: &cancellables)

        // While Shift is held the overlays take the mouse (the event tap
        // consumes the events anyway); otherwise they're click-through.
        inputMonitor.$isShiftHeld
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isHeld in
                guard let self else { return }
                for window in self.windows {
                    window.ignoresMouseEvents = !isHeld
                    if isHeld && self.isShown { window.orderFrontRegardless() }
                }
            }
            .store(in: &cancellables)

        // Rebuild the windows when displays are added, removed or rearranged.
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.rebuildWindows()
                if self.isShown { self.windows.forEach { $0.orderFrontRegardless() } }
            }
            .store(in: &cancellables)
    }

    private func makeWindow(for screen: NSScreen) -> NSWindow {
        // A non-activating panel (not a plain NSWindow): macOS only lets a
        // regular (Dock) app show windows over another app's full-screen
        // space if they're panels like this.
        let window = NSPanel(
            contentRect: screen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        window.isFloatingPanel = true
        window.hidesOnDeactivate = false // Panels hide when the app loses focus by default
        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = .statusBar // Above menu bar
        window.hasShadow = false
        window.ignoresMouseEvents = true // Click-through until Shift is held
        window.isReleasedWhenClosed = false
        // Appear on all spaces and over full-screen apps
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]

        let view = DrawingNSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        view.autoresizingMask = [.width, .height]
        view.monitor = inputMonitor
        window.contentView = view
        // Make sure it really covers the screen (borderless windows aren't
        // constrained, but set it explicitly in case the init clamped it).
        window.setFrame(screen.frame, display: false)
        return window
    }

    private func rebuildWindows() {
        windows.forEach { $0.orderOut(nil) }
        windows = NSScreen.screens.map(makeWindow(for:))
    }

    private func redrawAll() {
        for window in windows {
            window.contentView?.needsDisplay = true
        }
    }

    func show() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            // Don't activate the app here: the overlay is click-through and
            // activating pulled focus/ordering away from the user's windows.
            if self.windows.isEmpty { self.rebuildWindows() }
            self.isShown = true
            self.windows.forEach { $0.orderFrontRegardless() }
        }
        inputMonitor.start()
    }

    func hide() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.isShown = false
            self.windows.forEach { $0.orderOut(nil) }
        }
        inputMonitor.stop()
    }
}
