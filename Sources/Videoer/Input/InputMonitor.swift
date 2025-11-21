import Cocoa
import Combine
import OSLog
import CoreGraphics
import SwiftUI

class InputMonitor: ObservableObject {
    @Published var clickPosition: CGPoint?
    @Published var dragPath: [CGPoint] = []
    @Published var isDragging: Bool = false
    @Published var isEnabled: Bool = false
    @Published var isShiftHeld: Bool = false
    @Published var isMouseDown: Bool = false
    @Published var drawingColor: Color = .blue
    
    private var shiftTimer: Timer?
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var flagsMonitor: Any?
    private let logger = Logger(subsystem: "com.merchistoun.Videoer", category: "InputMonitor")
    var redrawCallback: (() -> Void)?
    
    func start() {
        self.isEnabled = true
        
        // Monitor Shift key (requires Accessibility permissions)
        flagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            print("🎨 NSEvent monitor fired: \(event.modifierFlags)")
            self?.handleFlagsChanged(event)
        }
        
        // Monitor mouse events using CGEvent tap (requires Accessibility permissions)
        let eventMask = (1 << CGEventType.leftMouseDown.rawValue) | (1 << CGEventType.leftMouseUp.rawValue) | (1 << CGEventType.leftMouseDragged.rawValue) | (1 << CGEventType.mouseMoved.rawValue)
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
        } else {
            print("🎨 MOUSE TAP: FAILED to create CGEvent tap - check Accessibility permissions")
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
        }
        eventTap = nil
        runLoopSource = nil
        
        // Reset state
        isEnabled = false
        isShiftHeld = false
        isDragging = false
        isMouseDown = false
        dragPath = []
        clickPosition = nil
    }
    
    private func handleFlagsChanged(_ event: NSEvent) {
        guard isEnabled else { return }
        let newShiftState = event.modifierFlags.contains(.shift)
        DispatchQueue.main.async {
            if newShiftState != self.isShiftHeld {
                self.isShiftHeld = newShiftState
                if newShiftState {
                    // Start drawing mode, but don't set initial point yet
                    self.isDragging = true
                    print("🎨 DRAWING MODE: Shift pressed, ready to draw")
                } else {
                    // Clear drawing when Shift is released
                    self.dragPath = []
                    self.clickPosition = nil
                    self.isDragging = false
                    self.redrawCallback?() // Redraw to clear the view
                    print("🎨 DRAWING CLEARED: Shift released")
                }
            }
        }
    }
    
    private func handleMouseEvent(event: CGEvent, type: CGEventType) -> Unmanaged<CGEvent>? {
        guard isEnabled else { return Unmanaged.passUnretained(event) }
        if isShiftHeld {
            // Consume mouse events when Shift is held
            let location = event.location
            DispatchQueue.main.async {
                switch type {
                case .leftMouseDown:
                    self.isMouseDown = true
                    if self.isDragging && self.dragPath.isEmpty {
                        // Start drawing from mouse down position
                        self.clickPosition = location
                        self.dragPath = [location]
                        print("🎨 DRAWING STARTED: Mouse down at \(location)")
                        self.redrawCallback?()
                    }
                case .leftMouseUp:
                    self.isMouseDown = false
                    print("🎨 MOUSE UP: Drawing paused")
                case .mouseMoved, .leftMouseDragged:
                    if self.isDragging && self.isMouseDown {
                        if self.dragPath.isEmpty {
                            // First move while mouse down: start drawing
                            self.clickPosition = location
                            self.dragPath = [location]
                            print("🎨 DRAWING STARTED: First move at \(location)")
                        } else {
                            // Continue drawing
                            self.dragPath.append(location)
                            print("🎨 DRAWING: Added point at \(location), total points: \(self.dragPath.count)")
                        }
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
