import SwiftUI
import CoreImage

struct CameraPreviewView: View {
    @ObservedObject var cameraManager: CameraManager
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // Allow dragging by clicking anywhere on the background
                WindowDragHandler()
                
                if let ciImage = cameraManager.currentFrame {
                    Image(nsImage: convert(ciImage))
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        // Make sure the image also allows dragging
                        .background(WindowDragHandler())
                } else {
                    Color.clear
                }
            }
        }
    }
    
    private func convert(_ ciImage: CIImage) -> NSImage {
        let rep = NSCIImageRep(ciImage: ciImage)
        let nsImage = NSImage(size: rep.size)
        nsImage.addRepresentation(rep)
        return nsImage
    }
}

// Helper for window dragging
struct WindowDragHandler: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = DraggableView()
        return view
    }
    
    func updateNSView(_ nsView: NSView, context: Context) {}
    
    class DraggableView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
    }
}

