import Foundation
import SwiftUI
import OSLog

class RecorderEngine: ObservableObject {
    @Published var isCameraEnabled: Bool = false
    @Published var errorMessage: String?
    
    // Camera overlay position (global screen coordinates)
    @Published var cameraOverlayPosition: CGPoint {
        didSet {
            UserDefaults.standard.set(NSStringFromPoint(NSPointFromCGPoint(cameraOverlayPosition)), forKey: "cameraOverlayPosition")
        }
    }
    @Published var cameraOverlayScale: CGFloat {
        didSet {
            UserDefaults.standard.set(cameraOverlayScale, forKey: "cameraOverlayScale")
        }
    }
    
    private let logger = Logger(subsystem: "com.merchistoun.Videoer", category: "RecorderEngine")
    
    @Published var cameraManager: CameraManager
    
    init() {
        self.cameraManager = CameraManager()
        
        // Load persisted values
        if let posString = UserDefaults.standard.string(forKey: "cameraOverlayPosition") {
            let pos = NSPointToCGPoint(NSPointFromString(posString))
            _cameraOverlayPosition = Published(initialValue: pos)
        } else {
            _cameraOverlayPosition = Published(initialValue: {
                if let screen = NSScreen.main {
                    let frame = screen.visibleFrame
                    return CGPoint(x: frame.maxX - 320, y: frame.minY + 20)
                }
                return CGPoint(x: 100, y: 100)
            }())
        }
        
        if let scale = UserDefaults.standard.object(forKey: "cameraOverlayScale") as? CGFloat {
            _cameraOverlayScale = Published(initialValue: scale)
        } else {
            _cameraOverlayScale = Published(initialValue: 0.25)
        }
    }
}
