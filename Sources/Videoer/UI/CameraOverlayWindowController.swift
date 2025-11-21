import SwiftUI
import AVFoundation
import ScreenCaptureKit
import OSLog

class CameraOverlayWindowController: NSObject, ObservableObject {
    private var window: NSWindow?
    private let recorderEngine: RecorderEngine
    private let cameraManager: CameraManager
    private let logger = Logger(subsystem: "com.merchistoun.Videoer", category: "CameraOverlay")
    
    @Published var screenImage: NSImage?
    
    init(recorderEngine: RecorderEngine, cameraManager: CameraManager) {
        self.recorderEngine = recorderEngine
        self.cameraManager = cameraManager
        super.init()
    }
    
    func show() {
        // Start camera for preview
        cameraManager.start()
        
        Task {
            await captureScreen()
            await MainActor.run {
                if window == nil {
                    createWindow()
                }
                window?.orderFrontRegardless()
                window?.makeKey()
            }
        }
    }
    
    private func captureScreen() async {
        guard let display = recorderEngine.selectedDisplay else {
            logger.warning("No display selected")
            return
        }
        
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
            guard let targetDisplay = content.displays.first(where: { $0.displayID == display.displayID }) else {
                logger.error("Could not find selected display")
                return
            }
            
            let filter = SCContentFilter(display: targetDisplay, excludingWindows: [])
            let config = SCStreamConfiguration()
            config.width = Int(targetDisplay.width)
            config.height = Int(targetDisplay.height)
            config.scalesToFit = false
            config.showsCursor = false
            
            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
            
            await MainActor.run {
                self.screenImage = NSImage(cgImage: image, size: NSSize(width: targetDisplay.width, height: targetDisplay.height))
            }
        } catch {
            logger.error("Failed to capture screen: \(error.localizedDescription)")
        }
    }
    
    func hide() {
        window?.orderOut(nil)
        cameraManager.stop()
    }
    
    private func createWindow() {
        let contentView = CameraPositioningView(
            recorderEngine: recorderEngine,
            cameraManager: cameraManager,
            windowController: self
        )
        
        let hostingView = NSHostingView(rootView: contentView)
        
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 400),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        
        window.title = "Position Camera Overlay"
        window.contentView = hostingView
        window.center()
        window.isReleasedWhenClosed = false
        window.level = .floating
        
        self.window = window
    }
}

struct CameraPositioningView: View {
    @ObservedObject var recorderEngine: RecorderEngine
    @ObservedObject var cameraManager: CameraManager
    @ObservedObject var windowController: CameraOverlayWindowController
    
    @State private var dragPosition: CGPoint = .zero
    @State private var isDragging: Bool = false
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // Show captured screen image as background
                if let screenImage = windowController.screenImage {
                    Image(nsImage: screenImage)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .opacity(0.8)
                } else {
                    Color.black.opacity(0.3)
                }
                
                Text("Drag the camera preview to set position")
                    .foregroundColor(.white)
                    .padding()
                    .background(Color.black.opacity(0.7))
                    .cornerRadius(8)
                    .position(x: geometry.size.width / 2, y: 30)
                
                // Camera preview
                if let currentFrame = cameraManager.currentFrame,
                   let screenImage = windowController.screenImage {
                    let imageRect = calculateImageRect(imageSize: screenImage.size, in: geometry.size)
                    
                    Image(decorative: currentFrame, scale: 1.0)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 150, height: 150)
                        .cornerRadius(8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Color.green, lineWidth: 3)
                        )
                        .position(
                            x: isDragging ? dragPosition.x : normalizedToViewPosition(recorderEngine.cameraOverlayPosition, imageRect: imageRect).x,
                            y: isDragging ? dragPosition.y : normalizedToViewPosition(recorderEngine.cameraOverlayPosition, imageRect: imageRect).y
                        )
                        .gesture(
                            DragGesture()
                                .onChanged { value in
                                    isDragging = true
                                    // Constrain drag to image bounds
                                    dragPosition = CGPoint(
                                        x: max(imageRect.minX, min(imageRect.maxX, value.location.x)),
                                        y: max(imageRect.minY, min(imageRect.maxY, value.location.y))
                                    )
                                }
                                .onEnded { value in
                                    isDragging = false
                                    // Convert view position to normalized coordinates using image bounds
                                    let constrainedPos = CGPoint(
                                        x: max(imageRect.minX, min(imageRect.maxX, value.location.x)),
                                        y: max(imageRect.minY, min(imageRect.maxY, value.location.y))
                                    )
                                    let normalizedPos = viewToNormalizedPosition(constrainedPos, imageRect: imageRect)
                                    recorderEngine.cameraOverlayPosition = normalizedPos
                                }
                        )
                } else {
                    Text("Camera not available")
                        .foregroundColor(.white)
                }
                
                VStack {
                    Spacer()
                    
                    HStack {
                        Button("Close") {
                            windowController.hide()
                        }
                        .keyboardShortcut(.escape)
                    }
                    .padding()
                }
            }
        }
        .frame(minWidth: 400, minHeight: 400)
    }
    
    // Calculate the actual rect where the image is displayed (accounting for aspect ratio scaling)
    private func calculateImageRect(imageSize: NSSize, in viewSize: CGSize) -> CGRect {
        let imageAspect = imageSize.width / imageSize.height
        let viewAspect = viewSize.width / viewSize.height
        
        var imageRect = CGRect.zero
        
        if imageAspect > viewAspect {
            // Image is wider - will be letterboxed top/bottom
            let scaledHeight = viewSize.width / imageAspect
            imageRect = CGRect(
                x: 0,
                y: (viewSize.height - scaledHeight) / 2,
                width: viewSize.width,
                height: scaledHeight
            )
        } else {
            // Image is taller - will be pillarboxed left/right
            let scaledWidth = viewSize.height * imageAspect
            imageRect = CGRect(
                x: (viewSize.width - scaledWidth) / 2,
                y: 0,
                width: scaledWidth,
                height: viewSize.height
            )
        }
        
        return imageRect
    }
    
    private func normalizedToViewPosition(_ normalized: CGPoint, imageRect: CGRect) -> CGPoint {
        // Convert normalized (0-1, bottom-left origin) to view coordinates within the image rect
        return CGPoint(
            x: imageRect.minX + (normalized.x * imageRect.width),
            y: imageRect.maxY - (normalized.y * imageRect.height)  // Flip Y for SwiftUI's top-left origin
        )
    }
    
    private func viewToNormalizedPosition(_ viewPos: CGPoint, imageRect: CGRect) -> CGPoint {
        // Convert view coordinates to normalized (0-1, bottom-left origin) within the image rect
        return CGPoint(
            x: (viewPos.x - imageRect.minX) / imageRect.width,
            y: (imageRect.maxY - viewPos.y) / imageRect.height  // Flip Y back to bottom-left origin
        )
    }
}

extension Image {
    init(decorative ciImage: CIImage, scale: CGFloat) {
        let context = CIContext()
        guard let cgImage = context.createCGImage(ciImage, from: ciImage.extent) else {
            self.init("placeholder")  // Fallback
            return
        }
        let nsImage = NSImage(cgImage: cgImage, size: .zero)
        self.init(nsImage: nsImage)
    }
}
