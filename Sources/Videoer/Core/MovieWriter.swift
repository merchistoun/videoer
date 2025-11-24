import Foundation
import AVFoundation
import OSLog

class MovieWriter {
    private var assetWriter: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var audioInput: AVAssetWriterInput?
    private var pixelBufferAdaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var isRecording = false
    private var isSessionStarted = false
    private var frameCount = 0
    private let logger = Logger(subsystem: "com.merchistoun.Videoer", category: "MovieWriter")
    
    func start(outputURL: URL, width: Int, height: Int) throws {
        do {
            assetWriter = try AVAssetWriter(outputURL: outputURL, fileType: .mov)
            
            let videoSettings: [String: Any] = [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: width,
                AVVideoHeightKey: height,
                AVVideoCompressionPropertiesKey: [
                    AVVideoAverageBitRateKey: width * height * 10,
                    AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                    AVVideoExpectedSourceFrameRateKey: 60
                ]
            ]
            
            videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
            videoInput?.expectsMediaDataInRealTime = true  // Real-time screen capture
            
            let audioSettings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVNumberOfChannelsKey: 2,
                AVSampleRateKey: 44100,
                AVEncoderBitRateKey: 128000
            ]
            
            audioInput = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
            audioInput?.expectsMediaDataInRealTime = true
            
            if let writer = assetWriter, let vInput = videoInput, let aInput = audioInput {
                if writer.canAdd(vInput) {
                    writer.add(vInput)
                    logger.info("✅ Video input added")
                }
                if writer.canAdd(aInput) {
                    writer.add(aInput)
                    logger.info("✅ Audio input added")
                }
                
                if writer.startWriting() {
                    isRecording = true
                    isSessionStarted = false
                    frameCount = 0
                    logger.info("✅ Started writing to \(outputURL.path)")
                } else {
                    logger.error("❌ Failed to start writing: \(writer.error?.localizedDescription ?? "Unknown error")")
                    throw writer.error ?? NSError(domain: "MovieWriter", code: -1, userInfo: nil)
                }
            }
        } catch {
            logger.error("❌ Failed to create asset writer: \(error.localizedDescription)")
            throw error
        }
    }
    
    // Helper to create a copy of the sample buffer to avoid race conditions with SCStream buffers
    private func copySampleBuffer(_ sampleBuffer: CMSampleBuffer) -> CMSampleBuffer? {
        guard let imageBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            return nil
        }
        
        // Lock the source buffer
        CVPixelBufferLockBaseAddress(imageBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(imageBuffer, .readOnly) }
        
        // Create a new pixel buffer
        var newPixelBuffer: CVPixelBuffer?
        let width = CVPixelBufferGetWidth(imageBuffer)
        let height = CVPixelBufferGetHeight(imageBuffer)
        let pixelFormat = CVPixelBufferGetPixelFormatType(imageBuffer)
        
        let options: [String: Any] = [
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
        ]
        
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            width,
            height,
            pixelFormat,
            options as CFDictionary,
            &newPixelBuffer
        )
        
        guard status == kCVReturnSuccess, let newBuffer = newPixelBuffer else {
            print("❌ Failed to create pixel buffer copy")
            return nil
        }
        
        // Copy the pixel data
        CVPixelBufferLockBaseAddress(newBuffer, [])
        defer { CVPixelBufferUnlockBaseAddress(newBuffer, []) }
        
        let srcBaseAddress = CVPixelBufferGetBaseAddress(imageBuffer)
        let destBaseAddress = CVPixelBufferGetBaseAddress(newBuffer)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(imageBuffer)
        let totalBytes = bytesPerRow * height
        
        memcpy(destBaseAddress, srcBaseAddress, totalBytes)
        
        // Create new sample buffer with copied pixel buffer
        var newSampleBuffer: CMSampleBuffer?
        var timingInfo = CMSampleTimingInfo()
        timingInfo.presentationTimeStamp = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        timingInfo.decodeTimeStamp = CMSampleBufferGetDecodeTimeStamp(sampleBuffer)
        timingInfo.duration = CMSampleBufferGetDuration(sampleBuffer)
        
        let formatDescription = CMSampleBufferGetFormatDescription(sampleBuffer)
        
        CMSampleBufferCreateReadyWithImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: newBuffer,
            formatDescription: formatDescription!,
            sampleTiming: &timingInfo,
            sampleBufferOut: &newSampleBuffer
        )
        
        return newSampleBuffer
    }
    
    func append(_ sampleBuffer: CMSampleBuffer) {
        guard isRecording else {
            logger.warning("⚠️ Not recording, dropping frame")
            return
        }
        
        guard let input = videoInput else {
            logger.error("❌ No video input")
            return
        }
        
        if !input.isReadyForMoreMediaData {
            logger.warning("⚠️ Video input not ready for more media data")
            return
        }
        
        // Copy the sample buffer to avoid issues with reused buffers
        var copiedBuffer: CMSampleBuffer?
        CMSampleBufferCreateCopy(allocator: kCFAllocatorDefault, sampleBuffer: sampleBuffer, sampleBufferOut: &copiedBuffer)
        guard let buffer = copiedBuffer else {
            logger.error("❌ Failed to copy sample buffer")
            return
        }
        
        startSessionIfNeeded(at: CMSampleBufferGetPresentationTimeStamp(buffer))
        
        if assetWriter?.status == .writing {
            if input.append(buffer) {
                frameCount += 1
                if frameCount == 1 {
                    logger.info("✅ First video frame written!")
                    print("✅ First video frame written!")
                } else if frameCount % 30 == 0 {
                    logger.info("📹 Written \(self.frameCount) video frames")
                }
            } else {
                let error = self.assetWriter?.error?.localizedDescription ?? "Unknown error"
                logger.error("❌ Failed to append video buffer: \(error)")
                print("❌ FAILED TO APPEND VIDEO: \(error)")
                print("   Writer status now: \(self.assetWriter?.status.rawValue ?? -1)")
            }
        } else {
            let status = self.assetWriter?.status.rawValue ?? -1
            let error = self.assetWriter?.error?.localizedDescription ?? "none"
            logger.error("❌ Asset writer status is not writing: \(status), error: \(error)")
            print("❌ WRITER NOT IN WRITING STATE: status=\(status), error=\(error)")
        }
    }
    
    func appendAudio(_ sampleBuffer: CMSampleBuffer) {
        guard isRecording, let input = audioInput, input.isReadyForMoreMediaData else { return }
        
        startSessionIfNeeded(at: CMSampleBufferGetPresentationTimeStamp(sampleBuffer))
        
        if assetWriter?.status == .writing {
            if input.append(sampleBuffer) {
                // Success
            } else {
                logger.error("❌ Failed to append audio buffer: \(self.assetWriter?.error?.localizedDescription ?? "Unknown error")")
            }
        }
    }
    
    private func startSessionIfNeeded(at timestamp: CMTime) {
        guard !isSessionStarted, let writer = assetWriter else { return }
        
        print("📍 Starting session at timestamp: \(timestamp.seconds)")
        writer.startSession(atSourceTime: timestamp)
        isSessionStarted = true
        logger.info("✅ Started session at \(timestamp.seconds)s")
        print("✅ Session started! Writer status: \(writer.status.rawValue)")
    }
    
    func stop() async {
        logger.info("🛑 Stopping MovieWriter... Total frames written: \(self.frameCount)")
        print("🛑 STOPPING MovieWriter... Frames written: \(self.frameCount)")
        
        isRecording = false
        isSessionStarted = false
        
        print("📍 Marking video/audio as finished...")
        videoInput?.markAsFinished()
        audioInput?.markAsFinished()
        
        if let writer = assetWriter {
            print("⏳ Asset writer status BEFORE finish: \(writer.status.rawValue)")
            logger.info("⏳ Waiting for asset writer to finish... Status: \(writer.status.rawValue)")
            
            await writer.finishWriting()
            
            print("📍 Asset writer status AFTER finish: \(writer.status.rawValue)")
            
            if writer.status == .completed {
                logger.info("✅ Asset writer finished successfully!")
                print("✅ ASSET WRITER COMPLETED!")
            } else if writer.status == .failed {
                let errorDesc = writer.error?.localizedDescription ?? "Unknown error"
                logger.error("❌ Asset writer failed: \(errorDesc)")
                print("❌ ASSET WRITER FAILED: \(errorDesc)")
            } else {
                logger.warning("⚠️ Asset writer status: \(writer.status.rawValue)")
                print("⚠️ Asset writer unexpected status: \(writer.status.rawValue)")
            }
        } else {
            print("⚠️ NO ASSET WRITER!")
        }
        
        // Clean up for next recording
        assetWriter = nil
        videoInput = nil
        audioInput = nil
        frameCount = 0
        
        logger.info("✅ MovieWriter stopped and cleaned up")
        print("✅ MovieWriter cleanup complete")
    }
}
