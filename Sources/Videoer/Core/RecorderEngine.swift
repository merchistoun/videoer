import Foundation
import SwiftUI
@preconcurrency import ScreenCaptureKit
import OSLog

class RecorderEngine: ObservableObject {
    @Published var isCameraEnabled: Bool = false
    @Published var availableContent: SCShareableContent?
    @Published var selectedDisplay: SCDisplay?
    @Published var selectedWindow: SCWindow?
    @Published var errorMessage: String?
    
    // Camera overlay position (global screen coordinates)
    @Published var cameraOverlayPosition: CGPoint = {
        if let screen = NSScreen.main {
            let frame = screen.visibleFrame
            return CGPoint(x: frame.maxX - 320, y: frame.minY + 20)
        }
        return CGPoint(x: 100, y: 100)
    }()
    @Published var cameraOverlayScale: CGFloat = 0.25 // Scale factor for camera size
    
    private let logger = Logger(subsystem: "com.merchistoun.Videoer", category: "RecorderEngine")
    
    @Published var cameraManager: CameraManager
    
    init() {
        self.cameraManager = CameraManager()
    }
    
    func refreshAvailableContent() async {
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            await MainActor.run {
                self.availableContent = content
                self.selectedDisplay = content.displays.first
            }
        } catch {
            logger.error("Failed to get shareable content: \(error.localizedDescription)")
            await MainActor.run {
                self.errorMessage = "Failed to access screen content. Please check Screen Recording permissions in System Settings."
            }
        }
    }
}
