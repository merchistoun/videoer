import Foundation
import ScreenCaptureKit
import OSLog

class StreamOutput: NSObject, SCStreamOutput {
    private let logger = Logger(subsystem: "com.merchistoun.Videoer", category: "StreamOutput")
    
    var movieWriter: MovieWriter?
    var cameraManager: CameraManager?
    weak var recorderEngine: RecorderEngine?
    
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
        
        // Always create a copy to avoid race conditions with SCStream buffer pool
        guard let originalPixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            return
        }
        
        var newPixelBuffer: CVPixelBuffer?
        let width = CVPixelBufferGetWidth(originalPixelBuffer)
        let height = CVPixelBufferGetHeight(originalPixelBuffer)
        let pixelFormat = CVPixelBufferGetPixelFormatType(originalPixelBuffer)
        
        CVPixelBufferCreate(
            kCFAllocatorDefault,
            width,
            height,
            pixelFormat,
            [kCVPixelBufferCGImageCompatibilityKey as String: true,
             kCVPixelBufferCGBitmapContextCompatibilityKey as String: true] as CFDictionary,
            &newPixelBuffer
        )
        
        guard let targetBuffer = newPixelBuffer else {
            return
        }
        
        // If we have a camera frame and camera is enabled, composite it
        if let cameraFrame = cameraManager?.currentFrame,
           let engine = recorderEngine,
           engine.isCameraEnabled {
            
            if frameCount == 1 {
                print("🎥 COMPOSITING CAMERA: Enabled!")
            }
            
            // Perform compositing on the new buffer
            let screenImage = CIImage(cvPixelBuffer: originalPixelBuffer)
            
            // Use scale from RecorderEngine
            let targetWidth = screenImage.extent.width * engine.cameraOverlayScale
            let scale = targetWidth / cameraFrame.extent.width
            let scaledCamera = cameraFrame.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            
            // Convert normalized position (0-1) to pixel coordinates
            // Note: CIImage uses bottom-left origin, position (0,0) = bottom-left, (1,1) = top-right
            let x = engine.cameraOverlayPosition.x * screenImage.extent.width
            let y = engine.cameraOverlayPosition.y * screenImage.extent.height
            
            // The positioning UI saves the CENTER of the camera, but CGAffineTransform translates
            // the origin (bottom-left corner). Offset by half the camera dimensions to center it.
            let cameraWidth = scaledCamera.extent.width
            let cameraHeight = scaledCamera.extent.height
            let centeredX = x - (cameraWidth / 2)
            let centeredY = y - (cameraHeight / 2)
            
            if frameCount == 1 {
                print("📍 Camera position: normalized(\(engine.cameraOverlayPosition.x), \(engine.cameraOverlayPosition.y)) -> pixels(\(x), \(y))")
                print("   Screen size: \(screenImage.extent.width)x\(screenImage.extent.height)")
                print("   Camera size: \(cameraWidth)x\(cameraHeight)")
                print("   Centered at: (\(centeredX), \(centeredY))")
            }
            
            let positionedCamera = scaledCamera.transformed(by: CGAffineTransform(translationX: centeredX, y: centeredY))
            
            // Composite
            let composited = positionedCamera.composited(over: screenImage)
            
            // Render to the new pixel buffer
            context.render(composited, to: targetBuffer)
        } else {
            // No compositing - just copy the original buffer data
            if frameCount == 1 {
                print("📹 NO COMPOSITING: Camera disabled or no frame")
                if let engine = recorderEngine {
                    print("   isCameraEnabled: \(engine.isCameraEnabled)")
                }
                print("   hasCurrentFrame: \(cameraManager?.currentFrame != nil)")
            }
            
            CVPixelBufferLockBaseAddress(originalPixelBuffer, .readOnly)
            CVPixelBufferLockBaseAddress(targetBuffer, [])
            
            let srcData = CVPixelBufferGetBaseAddress(originalPixelBuffer)
            let destData = CVPixelBufferGetBaseAddress(targetBuffer)
            let bytesPerRow = CVPixelBufferGetBytesPerRow(originalPixelBuffer)
            let totalBytes = bytesPerRow * height
            
            memcpy(destData, srcData, totalBytes)
            
            CVPixelBufferUnlockBaseAddress(targetBuffer, [])
            CVPixelBufferUnlockBaseAddress(originalPixelBuffer, .readOnly)
        }
        
        // Create new CMSampleBuffer with the copied/composited pixel buffer
        var newSampleBuffer: CMSampleBuffer?
        var timingInfo = CMSampleTimingInfo()
        timingInfo.presentationTimeStamp = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        timingInfo.decodeTimeStamp = CMSampleBufferGetDecodeTimeStamp(sampleBuffer)
        timingInfo.duration = CMSampleBufferGetDuration(sampleBuffer)
        
        if let formatDescription = CMSampleBufferGetFormatDescription(sampleBuffer) {
            CMSampleBufferCreateReadyWithImageBuffer(
                allocator: kCFAllocatorDefault,
                imageBuffer: targetBuffer,
                formatDescription: formatDescription,
                sampleTiming: &timingInfo,
                sampleBufferOut: &newSampleBuffer
            )
            
            if let finalBuffer = newSampleBuffer {
                writer.append(finalBuffer)
            }
        }
    }
}
