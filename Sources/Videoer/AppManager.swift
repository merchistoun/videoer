import SwiftUI

class AppManager: ObservableObject {
    let recorderEngine = RecorderEngine()
    let cameraManager = CameraManager()
    let overlayController: OverlayWindowController
    let inputMonitor = InputMonitor()
    let drawingOverlayController: DrawingOverlayWindowController
    
    init() {
        self.overlayController = OverlayWindowController(cameraManager: cameraManager)
        self.drawingOverlayController = DrawingOverlayWindowController(inputMonitor: inputMonitor)
    }
    
    func showOverlay() {
        overlayController.show()
    }
    
    func toggleDrawing(_ enabled: Bool) {
        if enabled {
            drawingOverlayController.show()
        } else {
            drawingOverlayController.hide()
        }
    }
}
