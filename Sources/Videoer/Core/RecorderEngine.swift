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
    
    private let logger = Logger(subsystem: "com.merchistoun.Videoer", category: "RecorderEngine")
    
    func toggleRecording() {
        if isRecording {
            stopRecording()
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
        configuration.pixelFormat = kCVPixelFormatType_32BGRA
        
        // Start MovieWriter
        let filename = "recording_\(Date().timeIntervalSince1970).mov"
        let outputURL = outputDirectory.appendingPathComponent(filename)
        
        do {
            try movieWriter.start(outputURL: outputURL, width: display.width, height: display.height)
            streamOutput.movieWriter = movieWriter
            lastRecordingURL = outputURL
        } catch {
            logger.error("Failed to start movie writer: \(error.localizedDescription)")
            errorMessage = "Failed to start recording: \(error.localizedDescription)"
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
                    self.logger.error("Failed to start capture: \(error.localizedDescription)")
                    DispatchQueue.main.async {
                        self.errorMessage = "Capture failed: \(error.localizedDescription)"
                        self.isRecording = false
                        self.stopRecording() // Ensure cleanup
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
    
    private func stopRecording() {
        isRecording = false
        
        stream?.stopCapture { error in
            if let error = error {
                self.logger.error("Failed to stop capture: \(error.localizedDescription)")
            } else {
                self.logger.info("Capture stopped")
            }
        }
        stream = nil
        
        audioRecorder.stop()
        cameraManager.stop()
        
        Task {
            await movieWriter.stop()
            logger.info("Recording saved to: \(self.lastRecordingURL?.path ?? "unknown")")
        }
    }
}

extension RecorderEngine: AudioRecorderDelegate {
    func audioRecorder(_ recorder: AudioRecorder, didOutput sampleBuffer: CMSampleBuffer) {
        movieWriter.appendAudio(sampleBuffer)
    }
}
