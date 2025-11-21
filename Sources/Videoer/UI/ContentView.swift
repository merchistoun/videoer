import SwiftUI
import ScreenCaptureKit

struct ContentView: View {
    @EnvironmentObject var appManager: AppManager
    @EnvironmentObject var recorderEngine: RecorderEngine
    
    var body: some View {
        VStack(spacing: 20) {
            Text("Videoer")
                .font(.largeTitle)
                .fontWeight(.bold)
            
            if let content = recorderEngine.availableContent {
                Picker("Display", selection: $recorderEngine.selectedDisplay) {
                    ForEach(content.displays, id: \.self) { display in
                        Text("Display \(display.displayID) (\(display.width)x\(display.height))")
                            .tag(display as SCDisplay?)
                    }
                }
                .pickerStyle(.menu)
                .padding(.horizontal)
                
                // Camera Selection
                if !recorderEngine.cameraManager.availableCameras.isEmpty {
                    Picker("Camera", selection: $recorderEngine.cameraManager.selectedCamera) {
                        ForEach(recorderEngine.cameraManager.availableCameras, id: \.self) { camera in
                            Text(camera.localizedName)
                                .tag(camera as AVCaptureDevice?)
                        }
                    }
                    .pickerStyle(.menu)
                    .padding(.horizontal)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle("Camera Overlay", isOn: $recorderEngine.isCameraEnabled)
                            .toggleStyle(.switch)
                        
                        Text("Tip: Caps Lock also toggles camera (if Accessibility permissions granted)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        
                        Button("Position Camera") {
                            appManager.showCameraPositioning()
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(.horizontal)
                }
            }
            
            HStack {
                Button(action: {
                    Task {
                        await recorderEngine.toggleRecording()
                    }
                }) {
                    Image(systemName: recorderEngine.isRecording ? "stop.circle.fill" : "record.circle.fill")
                        .resizable()
                        .frame(width: 64, height: 64)
                        .foregroundColor(recorderEngine.isRecording ? .red : .red)
                }
                .buttonStyle(.plain)
            }
            
            HStack {
                Text("Save to:")
                    .foregroundColor(.secondary)
                Text(recorderEngine.outputDirectory.lastPathComponent)
                    .truncationMode(.middle)
                Button("Change...") {
                    recorderEngine.selectOutputDirectory()
                }
            }
            .font(.caption)
            .padding(.bottom, 5)
            
            Toggle("Enable Drawing (Hold Shift to draw)", isOn: Binding(
                get: { appManager.inputMonitor.isEnabled },
                set: { appManager.toggleDrawing($0) }
            ))
            .toggleStyle(.switch)
            .padding()
            
            if recorderEngine.isRecording {
                Text("Recording...")
                    .foregroundColor(.red)
            } else {
                Text("Ready to Record")
                    .foregroundColor(.secondary)
            }
            
            if let error = recorderEngine.errorMessage {
                Text(error)
                    .foregroundColor(.red)
                    .font(.caption)
            }
            
            if let url = recorderEngine.lastRecordingURL {
                HStack {
                    Text("Last recording saved")
                        .font(.caption)
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    }
                    .buttonStyle(.link)
                }
            }
            
            Button("Check Permissions") {
                let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!
                NSWorkspace.shared.open(url)
            }
            .font(.caption)
            .padding(.top, 10)
        }
        .frame(minWidth: 400, minHeight: 300)
        .background(VisualEffectView(material: .hudWindow, blendingMode: .behindWindow))
        .task {
            await recorderEngine.refreshAvailableContent()
        }
    }
}

struct VisualEffectView: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode
    
    func makeNSView(context: Context) -> NSVisualEffectView {
        let visualEffectView = NSVisualEffectView()
        visualEffectView.material = material
        visualEffectView.blendingMode = blendingMode
        visualEffectView.state = .active
        return visualEffectView
    }
    
    func updateNSView(_ visualEffectView: NSVisualEffectView, context: Context) {
        visualEffectView.material = material
        visualEffectView.blendingMode = blendingMode
    }
}
