import Cocoa
import OSLog

class InputMonitor: ObservableObject {
    @Published var clickPosition: CGPoint?
    @Published var dragPath: [CGPoint] = []
    @Published var isDragging: Bool = false
    @Published var isEnabled: Bool = false
    @Published var isShiftHeld: Bool = false
    
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var flagsMonitor: Any?
    private let logger = Logger(subsystem: "com.merchistoun.Videoer", category: "InputMonitor")
    
    func start() {
        let eventMask = (1 << CGEventType.leftMouseDown.rawValue) |
                        (1 << CGEventType.leftMouseUp.rawValue) |
                        (1 << CGEventType.leftMouseDragged.rawValue)
        
        guard let eventTap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: CGEventMask(eventMask),
            callback: { proxy, type, event, refcon in
                let monitor = Unmanaged<InputMonitor>.fromOpaque(refcon!).takeUnretainedValue()
                monitor.handle(event: event, type: type)
                return Unmanaged.passUnretained(event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            logger.error("Failed to create event tap. Check Accessibility permissions.")
            return
        }
        
        self.eventTap = eventTap
        let runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, eventTap, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: eventTap, enable: true)
        self.runLoopSource = runLoopSource
        self.isEnabled = true
        
        // Monitor Shift key
        flagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.handleFlagsChanged(event)
        }
        
        NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.handleFlagsChanged(event)
            return event
        }
        
        logger.info("Input monitor started")
    }
    
    func stop() {
        if let eventTap = eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
            if let runLoopSource = runLoopSource {
                CFRunLoopRemoveSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
            }
        }
        
        if let flagsMonitor = flagsMonitor {
            NSEvent.removeMonitor(flagsMonitor)
        }
        
        eventTap = nil
        runLoopSource = nil
        flagsMonitor = nil
        isEnabled = false
    }
    
    private func handleFlagsChanged(_ event: NSEvent) {
        let newShiftState = event.modifierFlags.contains(.shift)
        DispatchQueue.main.async {
            self.isShiftHeld = newShiftState
            // Clear drawing when Shift is released
            if !newShiftState {
                self.dragPath = []
                self.clickPosition = nil
                self.isDragging = false
            }
        }
    }
    
    private func handle(event: CGEvent, type: CGEventType) {
        let location = event.location
        
        DispatchQueue.main.async {
            // Only handle drawing if Shift is held
            guard self.isShiftHeld else {
                return
            }
            
            switch type {
            case .leftMouseDown:
                self.clickPosition = location
                self.isDragging = false
                self.dragPath = [location]
                
            case .leftMouseDragged:
                self.isDragging = true
                self.dragPath.append(location)
                
            case .leftMouseUp:
                self.isDragging = false
                // Keep path visible briefly after mouse up while Shift is still held
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    if !self.isShiftHeld {
                        self.dragPath = []
                        self.clickPosition = nil
                    }
                }
                
            default:
                break
            }
        }
    }
}
