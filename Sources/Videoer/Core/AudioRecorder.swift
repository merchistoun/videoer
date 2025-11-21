import Foundation
import AVFoundation
import OSLog

protocol AudioRecorderDelegate: AnyObject {
    func audioRecorder(_ recorder: AudioRecorder, didOutput sampleBuffer: CMSampleBuffer)
}

class AudioRecorder: NSObject {
    weak var delegate: AudioRecorderDelegate?
    
    private let session = AVCaptureSession()
    private let output = AVCaptureAudioDataOutput()
    private let queue = DispatchQueue(label: "com.merchistoun.Videoer.audio")
    private let logger = Logger(subsystem: "com.merchistoun.Videoer", category: "AudioRecorder")
    
    override init() {
        super.init()
        setupSession()
    }
    
    private func setupSession() {
        session.beginConfiguration()
        
        guard let device = AVCaptureDevice.default(for: .audio) else {
            logger.error("No audio device found")
            session.commitConfiguration()
            return
        }
        
        do {
            let input = try AVCaptureDeviceInput(device: device)
            if session.canAddInput(input) {
                session.addInput(input)
            }
        } catch {
            logger.error("Failed to create audio input: \(error.localizedDescription)")
            session.commitConfiguration()
            return
        }
        
        if session.canAddOutput(output) {
            session.addOutput(output)
            output.setSampleBufferDelegate(self, queue: queue)
        }
        
        session.commitConfiguration()
    }
    
    func start() {
        Task {
            session.startRunning()
        }
    }
    
    func stop() {
        session.stopRunning()
    }
}

extension AudioRecorder: AVCaptureAudioDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        delegate?.audioRecorder(self, didOutput: sampleBuffer)
    }
}
