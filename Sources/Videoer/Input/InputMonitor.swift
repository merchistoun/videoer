import Cocoa
import Combine
import OSLog
import CoreGraphics
import SwiftUI

extension Color {
    init?(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            return nil
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

class InputMonitor: ObservableObject {
    @Published var drawingPaths: [[CGPoint]] = []
    @Published var isDragging: Bool = false
    @Published var isEnabled: Bool = false
    @Published var isShiftHeld: Bool = false
    @Published var isMouseDown: Bool = false
    @Published var drawingColor: Color {
        didSet {
            // Save to UserDefaults as hex string
            if let nsColor = NSColor(drawingColor).usingColorSpace(.deviceRGB) {
                let r = Int(nsColor.redComponent * 255)
                let g = Int(nsColor.greenComponent * 255)
                let b = Int(nsColor.blueComponent * 255)
                let hex = String(format: "#%02X%02X%02X", r, g, b)
                UserDefaults.standard.set(hex, forKey: "drawingColor")
            }
        }
    }
    @Published var errorMessage: String?
    
    private var shiftTimer: Timer?
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var flagsMonitor: Any?
    private let logger = Logger(subsystem: "com.merchistoun.Videoer", category: "InputMonitor")
    var redrawCallback: (() -> Void)?
    
    private var activationObserver: NSObjectProtocol?
    
    init() {
        // Load persisted color
        if let hex = UserDefaults.standard.string(forKey: "drawingColor"),
           let color = Color(hex: hex) {
            _drawingColor = Published(initialValue: color)
        } else {
            _drawingColor = Published(initialValue: .blue)
        }
        
        // Permission is usually granted in System Settings while drawing is
        // on; retry the event tap when the user switches back to Videoer.
        activationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self, self.isEnabled, self.eventTap == nil else { return }
            self.start()
        }
    }
    
    /// Installs the global monitors. Safe to call repeatedly: once running a
    /// second call does nothing, so listeners never stack up. If the event tap
    /// couldn't be created (no Accessibility permission yet), calling again
    /// retries it.
    func start() {
        if !isEnabled { isEnabled = true }
        guard eventTap == nil else { return }
        
        // Monitor Shift key (backup for the event tap's own Shift detection)
        if flagsMonitor == nil {
            flagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
                self?.handleFlagsChanged(event)
            }
        }
        
        // Monitor mouse events using CGEvent tap (requires Accessibility permissions)
        let eventMask = (1 << CGEventType.flagsChanged.rawValue) | (1 << CGEventType.leftMouseDown.rawValue) | (1 << CGEventType.leftMouseUp.rawValue) | (1 << CGEventType.leftMouseDragged.rawValue) | (1 << CGEventType.mouseMoved.rawValue)
        if let eventTap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap, // Consume events when Shift is held
            eventsOfInterest: CGEventMask(eventMask),
            callback: { proxy, type, event, refcon in
                let monitor = Unmanaged<InputMonitor>.fromOpaque(refcon!).takeUnretainedValue()
                return monitor.handleMouseEvent(event: event, type: type)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) {
            self.eventTap = eventTap
            let runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, eventTap, 0)
            CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
            CGEvent.tapEnable(tap: eventTap, enable: true)
            self.runLoopSource = runLoopSource
            print("🎨 MOUSE TAP: CGEvent tap created successfully")
            DispatchQueue.main.async {
                self.errorMessage = nil
            }
        } else {
            print("🎨 MOUSE TAP: FAILED to create CGEvent tap - check Accessibility permissions")
            // Ask macOS to show its Accessibility prompt (with a button that
            // opens System Settings). Only shown if not already granted.
            let promptKey = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([promptKey: true] as CFDictionary)
            DispatchQueue.main.async {
                self.errorMessage = "Drawing requires Accessibility permissions. Please add Videoer to Accessibility in System Settings > Privacy & Security > Accessibility."
            }
        }
        
        print("🎨 INPUT MONITOR: Started - Accessibility permissions check")
        logger.info("Input monitor started - checking for Accessibility permissions")
    }
    
    func stop() {
        if let flagsMonitor = flagsMonitor {
            NSEvent.removeMonitor(flagsMonitor)
        }
        flagsMonitor = nil
        
        if let eventTap = eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
            if let runLoopSource = runLoopSource {
                CFRunLoopRemoveSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
            }
            CFMachPortInvalidate(eventTap)
        }
        eventTap = nil
        runLoopSource = nil
        
        // Reset state
        if isEnabled { isEnabled = false }
        isShiftHeld = false
        isDragging = false
        isMouseDown = false
        drawingPaths = []
    }
    
    private func handleFlagsChanged(_ event: NSEvent) {
        updateShiftState(event.modifierFlags.contains(.shift))
    }
    
    private func updateShiftState(_ newShiftState: Bool) {
        DispatchQueue.main.async {
            if newShiftState != self.isShiftHeld {
                self.isShiftHeld = newShiftState
                if newShiftState {
                    // Start drawing mode
                    self.isDragging = true
                    print("🎨 DRAWING MODE: Shift pressed, ready to draw")
                } else {
                    // Clear drawing when Shift is released
                    self.drawingPaths = []
                    self.isDragging = false
                    self.redrawCallback?() // Redraw to clear the view
                    print("🎨 DRAWING CLEARED: Shift released")
                }
            }
        }
    }
    
    private func handleMouseEvent(event: CGEvent, type: CGEventType) -> Unmanaged<CGEvent>? {
        // macOS disables taps that are slow or interrupted; turn it back on.
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let eventTap { CGEvent.tapEnable(tap: eventTap, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        guard isEnabled else { return Unmanaged.passUnretained(event) }
        
        // Read Shift from the event itself. The session tap sees events bound
        // for every app, including this one (the NSEvent global monitor does
        // not see keys while Videoer is frontmost).
        let shiftDown = event.flags.contains(.maskShift)
        if type == .flagsChanged {
            updateShiftState(shiftDown)
            return Unmanaged.passUnretained(event)
        }
        if shiftDown != isShiftHeld { updateShiftState(shiftDown) }
        
        if shiftDown {
            // Consume mouse events when Shift is held
            let location = event.location
            DispatchQueue.main.async {
                switch type {
                case .leftMouseDown:
                    self.isMouseDown = true
                    if self.isDragging {
                        // Start new path
                        self.drawingPaths.append([location])
                        // print("🎨 DRAWING STARTED: New path at \(location)")
                        self.redrawCallback?()
                    }
                case .leftMouseUp:
                    self.isMouseDown = false
                    print("🎨 MOUSE UP: Drawing paused")
                case .mouseMoved, .leftMouseDragged:
                    if self.isDragging && self.isMouseDown, let lastIndex = self.drawingPaths.indices.last {
                        // Continue the last path
                        self.drawingPaths[lastIndex].append(location)
                        // print("🎨 DRAWING: Added point at \(location), path \(lastIndex) has \(self.drawingPaths[lastIndex].count) points")
                        self.redrawCallback?()
                    }
                default:
                    break
                }
            }
            return nil // Consume the event
        } else {
            return Unmanaged.passUnretained(event) // Pass through
        }
    }
}
