import SwiftUI
import Combine

class AppManager: ObservableObject {
    let recorderEngine = RecorderEngine()
    let inputMonitor = InputMonitor()
    let keyboardMonitor = KeyboardMonitor()
    
    let overlayController: OverlayWindowController
    let drawingOverlayController: DrawingOverlayWindowController
    let cameraOverlayController: CameraOverlayWindowController
    
    private var cancellables = Set<AnyCancellable>()
    
    init() {
        // Use the camera manager from recorderEngine, not a separate instance
        self.overlayController = OverlayWindowController(cameraManager: recorderEngine.cameraManager)
        self.drawingOverlayController = DrawingOverlayWindowController(inputMonitor: inputMonitor)
        self.cameraOverlayController = CameraOverlayWindowController(
            recorderEngine: recorderEngine,
            cameraManager: recorderEngine.cameraManager
        )
        
        // Start monitors
        inputMonitor.start()
        keyboardMonitor.start()
        
        // Watch Caps Lock to toggle camera
        keyboardMonitor.$isCapsLockOn
            .sink { [weak self] isOn in
                self?.recorderEngine.isCameraEnabled = isOn
            }
            .store(in: &cancellables)
    }
    
    func showOverlay() {
        overlayController.show()
    }
    
    func showCameraPositioning() {
        cameraOverlayController.show()
    }
    
    func toggleDrawing(_ enabled: Bool) {
        if enabled {
            drawingOverlayController.show()
        } else {
            drawingOverlayController.hide()
        }
    }
}
