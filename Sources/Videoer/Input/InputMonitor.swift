import Cocoa
import OSLog

class InputMonitor: ObservableObject {
    @Published var clickPosition: CGPoint?
    @Published var dragPath: [CGPoint] = []
    @Published var isDragging: Bool = false
    @Published var isEnabled: Bool = false
    
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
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
        
        logger.info("Input monitor started")
    }
    
    func stop() {
        if let eventTap = eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
            if let runLoopSource = runLoopSource {
                CFRunLoopRemoveSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
            }
        }
        eventTap = nil
        runLoopSource = nil
        isEnabled = false
    }
    
    private func handle(event: CGEvent, type: CGEventType) {
        let location = event.location
        
        DispatchQueue.main.async {
            switch type {
            case .leftMouseDown:
                self.clickPosition = location
                self.isDragging = false
                self.dragPath = [location]
                
                // Auto-hide click after a delay
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    if self.clickPosition == location {
                        self.clickPosition = nil
                    }
                }
                
            case .leftMouseDragged:
                self.isDragging = true
                self.dragPath.append(location)
                
            case .leftMouseUp:
                self.isDragging = false
                // Keep path for a moment or clear?
                // Requirement: "highlighted as if drawing on the screen"
                // Usually this means the trail stays for a bit or fades.
                
                // Let's clear it after a delay
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    self.dragPath = []
                }
                
            default:
                break
            }
        }
    }
}
