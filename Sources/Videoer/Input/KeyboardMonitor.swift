import Cocoa
import OSLog

class KeyboardMonitor: ObservableObject {
    @Published var isCapsLockOn: Bool = false
    
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var fallbackMonitor: Any?
    private var usingEventTap: Bool = false
    private let logger = Logger(subsystem: "com.merchistoun.Videoer", category: "KeyboardMonitor")
    
    func start() {
        // Try to create event tap to intercept and consume Caps Lock events
        let eventMask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue) | (1 << CGEventType.flagsChanged.rawValue)
        
        if let eventTap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(eventMask),
            callback: { (proxy, type, event, refcon) -> Unmanaged<CGEvent>? in
                let mySelf = Unmanaged<KeyboardMonitor>.fromOpaque(refcon!).takeUnretainedValue()
                return mySelf.handleEvent(proxy: proxy, type: type, event: event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) {
            self.eventTap = eventTap
            
            // Create a run loop source and add it to the current run loop
            let runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, eventTap, 0)
            CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
            self.runLoopSource = runLoopSource
            
            // Enable the event tap
            CGEvent.tapEnable(tap: eventTap, enable: true)
            usingEventTap = true
            
            logger.info("✅ Keyboard monitor started with event tap (Caps Lock won't affect OS)")
        } else {
            logger.warning("⚠️ Failed to create event tap - falling back to NSEvent monitoring")
            logger.warning("   Caps Lock will affect both app AND OS state")
            logger.warning("   Grant Accessibility permissions in System Settings > Privacy & Security > Accessibility")
            setupFallbackMonitoring()
        }
        
        // Check initial state
        let currentFlags = NSEvent.modifierFlags
        isCapsLockOn = currentFlags.contains(.capsLock)
        
        logger.info("Caps Lock initial state: \(self.isCapsLockOn)")
    }
    
    private func setupFallbackMonitoring() {
        // Fallback: Use NSEvent monitoring (won't prevent OS state change)
        fallbackMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.handleFlagsChanged(event)
        }
        
        // Also add local monitor for when our app is in focus
        NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.handleFlagsChanged(event)
            return event
        }
    }
    
    private func handleFlagsChanged(_ event: NSEvent) {
        let newState = event.modifierFlags.contains(.capsLock)
        if newState != isCapsLockOn {
            DispatchQueue.main.async {
                self.isCapsLockOn = newState
                self.logger.info("Caps Lock changed to: \(newState)")
            }
        }
    }
    
    func stop() {
        if let eventTap = eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
            self.eventTap = nil
            self.runLoopSource = nil
        }
        
        if let monitor = fallbackMonitor {
            NSEvent.removeMonitor(monitor)
            fallbackMonitor = nil
        }
        
        logger.info("Keyboard monitor stopped")
    }
    
    private func handleEvent(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        // Check if this is a Caps Lock event (keyCode 57)
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        
        if keyCode == 57 { // Caps Lock key
            // Toggle our internal state on key down
            if type == .keyDown {
                DispatchQueue.main.async {
                    self.isCapsLockOn.toggle()
                    self.logger.info("Caps Lock toggled to: \(self.isCapsLockOn)")
                }
            }
            
            // Consume the event - don't pass it to the OS
            return nil
        }
        
        // Pass through all other events
        return Unmanaged.passUnretained(event)
    }
    
    deinit {
        stop()
    }
}
