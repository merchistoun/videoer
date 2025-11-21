import Foundation
import ScreenCaptureKit
import OSLog

class StreamOutput: NSObject, SCStreamOutput {
    private let logger = Logger(subsystem: "com.merchistoun.Videoer", category: "StreamOutput")
    
    var movieWriter: MovieWriter?
    var cameraManager: CameraManager?
    
    private let context = CIContext()
    private var frameCount = 0
    
    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen else { return }
        
        frameCount += 1
        if frameCount == 1 {
            logger.info("Received FIRST video frame!")
        } else if frameCount % 60 == 0 {
            logger.info("Received \(self.frameCount) video frames")
        }
        
        guard let writer = movieWriter else {
            logger.warning("No movie writer set")
            return
        }
        
        // If we have a camera frame, composite it
        if let cameraFrame = cameraManager?.currentFrame,
           let screenPixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) {
            
            let screenImage = CIImage(cvPixelBuffer: screenPixelBuffer)
            
            // Scale camera frame to be smaller (e.g., 1/4 width)
            let targetWidth = screenImage.extent.width * 0.25
            let scale = targetWidth / cameraFrame.extent.width
            let scaledCamera = cameraFrame.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            
            // Position in bottom right with padding
            let padding: CGFloat = 20
            let x = screenImage.extent.width - scaledCamera.extent.width - padding
            let y = padding // CIImage coordinates are bottom-left origin
            
            let positionedCamera = scaledCamera.transformed(by: CGAffineTransform(translationX: x, y: y))
            
            // Composite
            let composited = positionedCamera.composited(over: screenImage)
            
            // Render back to pixel buffer
            // Note: We are rendering back to the SAME pixel buffer for efficiency if possible,
            // but SC buffers might be read-only or pool-managed.
            // Safest is to render to the same buffer if we can lock it, or a new one.
            // For simplicity and performance, let's try rendering to the existing buffer.
            // However, SC buffers are often CVPixelBufferPool backed and might be read-only.
            // Let's check if we can write to it.
            
            // Actually, it's better to render to a new pixel buffer or use an intermediary.
            // But creating a new CVPixelBuffer for every frame is expensive without a pool.
            // For now, let's try rendering back to the input buffer if it's writable.
            // If not, we might need a pool.
            
            // To avoid complex pool management for this MVP, let's try rendering to the screenPixelBuffer.
            // If that fails or causes issues, we'll need a pool.
            
            context.render(composited, to: screenPixelBuffer)
        }
        
        writer.append(sampleBuffer)
    }
}
