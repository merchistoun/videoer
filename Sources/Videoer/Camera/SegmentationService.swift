import Foundation
import Vision
import CoreImage
import OSLog

class SegmentationService {
    private let request = VNGeneratePersonSegmentationRequest()
    private let context = CIContext()
    private let logger = Logger(subsystem: "com.merchistoun.Videoer", category: "SegmentationService")
    
    init() {
        request.qualityLevel = .balanced
        request.outputPixelFormat = kCVPixelFormatType_OneComponent8
    }
    
    func removeBackground(from pixelBuffer: CVPixelBuffer) -> CIImage? {
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, options: [:])
        
        do {
            try handler.perform([request])
            
            guard let maskPixelBuffer = request.results?.first?.pixelBuffer else {
                return nil
            }
            
            let originalImage = CIImage(cvPixelBuffer: pixelBuffer)
            var maskImage = CIImage(cvPixelBuffer: maskPixelBuffer)
            
            // Scale mask to match original image size
            let scaleX = originalImage.extent.width / maskImage.extent.width
            let scaleY = originalImage.extent.height / maskImage.extent.height
            maskImage = maskImage.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
            
            // The mask is white for person, black for background.
            // We want to use it as an alpha mask.
            // CIBlendWithMask:
            // inputImage: The image to use as the foreground.
            // inputBackgroundImage: The image to use as the background. (We want transparent)
            // inputMaskImage: The mask image.
            
            let blended = originalImage.applyingFilter("CIBlendWithMask", parameters: [
                kCIInputImageKey: originalImage,
                kCIInputBackgroundImageKey: CIImage.empty(), // Transparent background
                kCIInputMaskImageKey: maskImage
            ])
            
            return blended
        } catch {
            logger.error("Segmentation failed: \(error.localizedDescription)")
            return nil
        }
    }
}
