import SwiftUI
import Combine

class AppManager: ObservableObject {
    let recorderEngine = RecorderEngine()
    var inputMonitor = InputMonitor()
    let keyboardMonitor = KeyboardMonitor()
    
    let overlayController: OverlayWindowController
    let drawingOverlayController: DrawingOverlayWindowController
    
    private var cancellables = Set<AnyCancellable>()
    
    init() {
        // Use the camera manager from recorderEngine, not a separate instance
        self.overlayController = OverlayWindowController(cameraManager: recorderEngine.cameraManager, recorderEngine: recorderEngine)
        self.drawingOverlayController = DrawingOverlayWindowController(
            inputMonitor: inputMonitor,
            displayProvider: { [weak recorderEngine] in
                recorderEngine?.selectedDisplay
            }
        )
        
        // Connect drawing overlay to recorder engine
        // recorderEngine.drawingOverlayController = drawingOverlayController // Not needed anymore
        
        // Drawing overlay will be shown/hidden by input monitor state
        // drawingOverlayController.show() // Removed: only show when drawing is enabled

        // Start monitors
        inputMonitor.start()
        keyboardMonitor.start()
        
        // Watch camera enabled state to show/hide overlay
        recorderEngine.$isCameraEnabled
            .sink { [weak self] isEnabled in
                if isEnabled {
                    self?.overlayController.show()
                } else {
                    self?.overlayController.hide()
                }
            }
            .store(in: &cancellables)
        
        // Drawing overlay will be controlled by UI toggle directly
        // Removed automatic start/stop to avoid initialization loops
        
        // Keep overlay aligned with selected display
        recorderEngine.$selectedDisplay
            .sink { [weak self] _ in
                self?.drawingOverlayController.updateFrame()
            }
            .store(in: &cancellables)
    }
    
    func showOverlay() {
        overlayController.show()
    }
    
    func toggleDrawing(_ enabled: Bool) {
        inputMonitor.isEnabled = enabled
        if enabled {
            inputMonitor.start()
            drawingOverlayController.show()
        } else {
            inputMonitor.stop()
            drawingOverlayController.hide()
        }
    }
}
