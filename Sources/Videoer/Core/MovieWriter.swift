import Foundation
import AVFoundation
import OSLog

class MovieWriter {
    private var assetWriter: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var audioInput: AVAssetWriterInput?
    private var isRecording = false
    private var isSessionStarted = false
    private let logger = Logger(subsystem: "com.merchistoun.Videoer", category: "MovieWriter")
    
    func start(outputURL: URL, width: Int, height: Int) throws {
        do {
            assetWriter = try AVAssetWriter(outputURL: outputURL, fileType: .mov)
            
            let videoSettings: [String: Any] = [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: width,
                AVVideoHeightKey: height
            ]
            
            videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
            videoInput?.expectsMediaDataInRealTime = true
            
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
                }
                if writer.canAdd(aInput) {
                    writer.add(aInput)
                }
                
                if writer.startWriting() {
                    isRecording = true
                    isSessionStarted = false
                    logger.info("Started writing to \(outputURL.path)")
                } else {
                    logger.error("Failed to start writing: \(writer.error?.localizedDescription ?? "Unknown error")")
                    throw writer.error ?? NSError(domain: "MovieWriter", code: -1, userInfo: nil)
                }
            }
        } catch {
            logger.error("Failed to create asset writer: \(error.localizedDescription)")
            throw error
        }
    }
    
    func append(_ sampleBuffer: CMSampleBuffer) {
        guard isRecording else {
            logger.warning("Not recording, dropping frame")
            return
        }
        
        guard let input = videoInput else {
            logger.error("No video input")
            return
        }
        
        if !input.isReadyForMoreMediaData {
            logger.warning("Video input not ready for more media data")
            return
        }
        
        startSessionIfNeeded(at: CMSampleBufferGetPresentationTimeStamp(sampleBuffer))
        
        if assetWriter?.status == .writing {
            if input.append(sampleBuffer) {
                // Success
            } else {
                logger.error("Failed to append video buffer: \(self.assetWriter?.error?.localizedDescription ?? "Unknown error")")
            }
        } else {
            logger.error("Asset writer status is not writing: \(self.assetWriter?.status.rawValue ?? -1), error: \(self.assetWriter?.error?.localizedDescription ?? "none")")
        }
    }
    
    func appendAudio(_ sampleBuffer: CMSampleBuffer) {
        guard isRecording, let input = audioInput, input.isReadyForMoreMediaData else { return }
        
        startSessionIfNeeded(at: CMSampleBufferGetPresentationTimeStamp(sampleBuffer))
        
        if assetWriter?.status == .writing {
            if input.append(sampleBuffer) {
                // Success
            } else {
                logger.error("Failed to append audio buffer: \(self.assetWriter?.error?.localizedDescription ?? "Unknown error")")
            }
        }
    }
    
    private func startSessionIfNeeded(at timestamp: CMTime) {
        guard !isSessionStarted, let writer = assetWriter else { return }
        
        writer.startSession(atSourceTime: timestamp)
        isSessionStarted = true
        logger.info("Started session at \(timestamp.seconds)")
    }
    
    func stop() async {
        isRecording = false
        isSessionStarted = false
        videoInput?.markAsFinished()
        audioInput?.markAsFinished()
        await assetWriter?.finishWriting()
        logger.info("Finished writing")
    }
}
