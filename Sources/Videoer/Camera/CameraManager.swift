import Foundation
import AVFoundation
import OSLog
import CoreImage

class CameraManager: NSObject, ObservableObject {
    @Published var currentFrame: CIImage?
    @Published var availableCameras: [AVCaptureDevice] = []
    @Published var selectedCamera: AVCaptureDevice? {
        didSet {
            if oldValue != selectedCamera {
                setupSession()
            }
        }
    }
    
    private let session = AVCaptureSession()
    private let output = AVCaptureVideoDataOutput()
    private let queue = DispatchQueue(label: "com.merchistoun.Videoer.camera")
    private let logger = Logger(subsystem: "com.merchistoun.Videoer", category: "CameraManager")
    private let segmentationService = SegmentationService()
    
    override init() {
        super.init()
        discoverCameras()
        checkPermission()
    }
    
    private func discoverCameras() {
        let deviceTypes: [AVCaptureDevice.DeviceType]
        if #available(macOS 14.0, *) {
            deviceTypes = [.builtInWideAngleCamera, .external]
        } else {
            deviceTypes = [.builtInWideAngleCamera, .externalUnknown]
        }
        
        let discoverySession = AVCaptureDevice.DiscoverySession(
            deviceTypes: deviceTypes,
            mediaType: .video,
            position: .unspecified
        )
        
        DispatchQueue.main.async {
            self.availableCameras = discoverySession.devices
            if self.selectedCamera == nil {
                self.selectedCamera = self.availableCameras.first(where: { $0.position == .front }) ?? self.availableCameras.first
            }
        }
    }
    
    private func checkPermission() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            // Only setup if we have a selected camera
            if selectedCamera != nil {
                setupSession()
            }
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                if granted {
                    DispatchQueue.main.async {
                        if self.selectedCamera != nil {
                            self.setupSession()
                        }
                    }
                } else {
                    self.logger.error("Camera permission denied")
                }
            }
        case .denied, .restricted:
            logger.error("Camera permission denied or restricted")
        @unknown default:
            break
        }
    }
    
    private func setupSession() {
        session.beginConfiguration()
        
        // Remove existing inputs
        session.inputs.forEach { session.removeInput($0) }
        
        // Add input
        guard let device = selectedCamera else {
            logger.error("No camera selected")
            session.commitConfiguration()
            return
        }
        
        do {
            let input = try AVCaptureDeviceInput(device: device)
            if session.canAddInput(input) {
                session.addInput(input)
            }
        } catch {
            logger.error("Failed to create camera input: \(error.localizedDescription)")
            session.commitConfiguration()
            return
        }
        
        // Add output
        if session.outputs.isEmpty {
            if session.canAddOutput(output) {
                session.addOutput(output)
                output.setSampleBufferDelegate(self, queue: queue)
                // Ensure we get 32BGRA for easier processing
                output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            }
        }
        
        session.commitConfiguration()
    }
    
    func start() {
        Task {
            if !session.isRunning {
                session.startRunning()
            }
        }
    }
    
    func stop() {
        if session.isRunning {
            session.stopRunning()
        }
    }
}

extension CameraManager: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        
        // Process on the camera queue, but update UI on main
        if let processedImage = segmentationService.removeBackground(from: pixelBuffer) {
            // We need to make sure the image is ready for display/compositing
            // The CIImage is lazy, so this is just a recipe
            DispatchQueue.main.async {
                self.currentFrame = processedImage
            }
        }
    }
}
