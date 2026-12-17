import SwiftUI
import CoreImage

struct CameraPreviewView: View {
    @ObservedObject var cameraManager: CameraManager
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // Dragging is handled by DragContainerView (OverlayWindowController).
                if let ciImage = cameraManager.currentFrame {
                    Image(nsImage: convert(ciImage))
                        .resizable()
                        .aspectRatio(contentMode: .fit)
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

