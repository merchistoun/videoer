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
        self.drawingOverlayController = DrawingOverlayWindowController(inputMonitor: inputMonitor)
        
        // Connect drawing overlay to recorder engine
        // recorderEngine.drawingOverlayController = drawingOverlayController // Not needed anymore
        
        // Drawing overlay will be shown/hidden by input monitor state
        // drawingOverlayController.show() // Removed: only show when drawing is enabled

        // Start monitors. The input (drawing) monitor is NOT started here: it is
        // started/stopped only by the drawing overlay via toggleDrawing(_:).
        keyboardMonitor.start()
        
        // InputMonitor is a nested ObservableObject, so SwiftUI won't see its
        // changes through AppManager on its own. Forward the properties the UI
        // reads (the Drawing Mode toggle and the error text).
        inputMonitor.$isEnabled.removeDuplicates().map { _ in () }
            .merge(with: inputMonitor.$errorMessage.map { _ in () })
            .sink { [weak self] in self?.objectWillChange.send() }
            .store(in: &cancellables)
        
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
    }
    
    func showOverlay() {
        overlayController.show()
    }
    
    func toggleDrawing(_ enabled: Bool) {
        // show()/hide() start and stop the input monitor.
        if enabled {
            drawingOverlayController.show()
        } else {
            drawingOverlayController.hide()
        }
    }
}
