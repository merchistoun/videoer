import SwiftUI
import Combine

class AppManager: ObservableObject {
    let recorderEngine = RecorderEngine()
    var inputMonitor = InputMonitor()
    let keyboardMonitor = KeyboardMonitor()
    
    let overlayController: OverlayWindowController
    let drawingOverlayController: DrawingOverlayWindowController
    let cameraOverlayController: CameraOverlayWindowController
    
    private var cancellables = Set<AnyCancellable>()
    
    init() {
        // Use the camera manager from recorderEngine, not a separate instance
        self.overlayController = OverlayWindowController(cameraManager: recorderEngine.cameraManager)
        self.drawingOverlayController = DrawingOverlayWindowController(
            inputMonitor: inputMonitor,
            displayProvider: { [weak recorderEngine] in
                recorderEngine?.selectedDisplay
            }
        )
        self.cameraOverlayController = CameraOverlayWindowController(
            recorderEngine: recorderEngine,
            cameraManager: recorderEngine.cameraManager
        )
        
        // Connect drawing overlay to recorder engine
        recorderEngine.drawingOverlayController = drawingOverlayController
        
        // Drawing overlay will be shown/hidden by recorder engine during recording
        // drawingOverlayController.show() // Removed: only show during recording

        // Start monitors
        // inputMonitor.start() // Moved to recording start
        keyboardMonitor.start()
        
        // Watch Caps Lock to toggle camera
        keyboardMonitor.$isCapsLockOn
            .sink { [weak self] isOn in
                self?.recorderEngine.isCameraEnabled = isOn
            }
            .store(in: &cancellables)
        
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
    
    func showCameraPositioning() {
        cameraOverlayController.show()
    }
}
