import Foundation
import SwiftUI
import ScreenCaptureKit
import OSLog

class RecorderEngine: ObservableObject {
    @Published var isRecording: Bool = false
    @Published var isCameraEnabled: Bool = false
    @Published var availableContent: SCShareableContent?
    @Published var selectedDisplay: SCDisplay?
    @Published var selectedWindow: SCWindow?
    @Published var lastRecordingURL: URL?
    @Published var errorMessage: String?
    @Published var outputDirectory: URL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
    
    // Camera overlay position (normalized coordinates 0-1, where 0,0 is bottom-left, 1,1 is top-right)
    @Published var cameraOverlayPosition: CGPoint = CGPoint(x: 0.75, y: 0.1) // Default: bottom-right
    @Published var cameraOverlayScale: CGFloat = 0.25 // Scale factor for camera size
    
    private let logger = Logger(subsystem: "com.merchistoun.Videoer", category: "RecorderEngine")
    
    func toggleRecording() async {
        if isRecording {
            await stopRecording()
        } else {
            startRecording()
        }
    }
    
    func selectOutputDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Select Output Folder"
        
        if panel.runModal() == .OK, let url = panel.url {
            outputDirectory = url
            // Save to UserDefaults (simple persistence)
            UserDefaults.standard.set(url.path, forKey: "outputDirectory")
        }
    }
    
    func refreshAvailableContent() async {
        // Load preference
        if let path = UserDefaults.standard.string(forKey: "outputDirectory") {
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue {
                outputDirectory = URL(fileURLWithPath: path)
            }
        }
        
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            DispatchQueue.main.async {
                self.availableContent = content
                self.selectedDisplay = content.displays.first
            }
        } catch {
            logger.error("Failed to get shareable content: \(error.localizedDescription)")
            DispatchQueue.main.async {
                self.errorMessage = "Failed to access screen content. Please check Screen Recording permissions in System Settings."
            }
        }
    }
    
    private var stream: SCStream?
    private let streamOutput = StreamOutput()
    private let movieWriter = MovieWriter()
    private let audioRecorder = AudioRecorder()
    @Published var cameraManager = CameraManager()
    
    init() {
        audioRecorder.delegate = self
        streamOutput.cameraManager = cameraManager
        streamOutput.recorderEngine = self
    }
    
    private func startRecording() {
        guard let display = selectedDisplay else {
            logger.error("No display selected")
            errorMessage = "No display selected"
            return
        }
        
        let filter = SCContentFilter(display: display, excludingWindows: [])
        
        let configuration = SCStreamConfiguration()
        configuration.width = display.width
        configuration.height = display.height
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 60)
        configuration.queueDepth = 5
        configuration.showsCursor = true
        configuration.backgroundColor = .black
        
        // Explicitly set pixel format for H.264 compatibility
        configuration.pixelFormat = kCVPixelFormatType_32BGRA
        
        // Start MovieWriter
        let filename = "recording_\(Date().timeIntervalSince1970).mov"
        let outputURL = outputDirectory.appendingPathComponent(filename)
        
        do {
            try movieWriter.start(outputURL: outputURL, width: display.width, height: display.height)
            streamOutput.movieWriter = movieWriter
            lastRecordingURL = outputURL
            print("📹 RECORDING STARTED: \(outputURL.path)")
            print("📹 Resolution: \(display.width)x\(display.height)")
        } catch {
            logger.error("Failed to start movie writer: \(error.localizedDescription)")
            errorMessage = "Failed to start recording: \(error.localizedDescription)"
            print("❌ FAILED TO START: \(error.localizedDescription)")
            return
        }
        
        // Start Audio
        audioRecorder.start()
        
        // Start Camera if enabled
        if isCameraEnabled {
            cameraManager.start()
        }
        
        do {
            stream = SCStream(filter: filter, configuration: configuration, delegate: nil)
            try stream?.addStreamOutput(streamOutput, type: .screen, sampleHandlerQueue: DispatchQueue(label: "com.merchistoun.Videoer.stream"))
            
            stream?.startCapture { error in
                if let error = error {
                    self.logger.error("Stream error: \(error.localizedDescription)")
                    DispatchQueue.main.async {
                        self.errorMessage = "Capture failed: \(error.localizedDescription)"
                        self.isRecording = false
                        Task {
                            await self.stopRecording() // Ensure cleanup
                        }
                    }
                } else {
                    self.logger.info("Capture started")
                    DispatchQueue.main.async {
                        self.isRecording = true
                    }
                }
            }
        } catch {
            logger.error("Failed to create stream: \(error.localizedDescription)")
            errorMessage = "Stream creation failed: \(error.localizedDescription)"
            isRecording = false
        }
    }
    
    private func stopRecording() async {
        isRecording = false
        
        // Stop capture stream and wait for completion
        if let stream = stream {
            do {
                try await stream.stopCapture()
                logger.info("✅ Capture stopped successfully")
            } catch {
                logger.error("Failed to stop capture: \(error.localizedDescription)")
            }
        }
        stream = nil
        
        audioRecorder.stop()
        cameraManager.stop()
        
        // Wait for movie writer to finish writing
        await movieWriter.stop()
        logger.info("Recording saved to: \(self.lastRecordingURL?.path ?? "unknown")")
        print("✅ RECORDING SAVED: \(self.lastRecordingURL?.path ?? "unknown")")
    }
}

extension RecorderEngine: AudioRecorderDelegate {
    func audioRecorder(_ recorder: AudioRecorder, didOutput sampleBuffer: CMSampleBuffer) {
        movieWriter.appendAudio(sampleBuffer)
    }
}
