import SwiftUI
import ScreenCaptureKit

struct ContentView: View {
    @EnvironmentObject var appManager: AppManager
    @EnvironmentObject var recorderEngine: RecorderEngine
    
    @State private var colorPanelDelegate = ColorPanelDelegate()
    
    var body: some View {
        VStack(spacing: 20) {
            Text("Videoer - Screen Overlays")
                .font(.largeTitle)
                .fontWeight(.bold)
            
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
            }
            
            HStack {
                Toggle("Webcam Overlay", isOn: $recorderEngine.isCameraEnabled)
                    .toggleStyle(.switch)
                
                Toggle("Drawing Mode", isOn: $appManager.inputMonitor.isEnabled)
                    .toggleStyle(.switch)
                    .onChange(of: appManager.inputMonitor.isEnabled) { oldValue, newValue in
                        appManager.toggleDrawing(newValue)
                    }
            }
            .padding(.horizontal)
            
            VStack(alignment: .leading) {
                Text("Camera Size: \(Int(recorderEngine.cameraOverlayScale * 100))%")
                Slider(value: $recorderEngine.cameraOverlayScale, in: 0.1...1.0, step: 0.05)
                    .padding(.horizontal)
            }
            .padding(.horizontal)
            
            HStack {
                Text("Drawing Color:")
                Button("Choose Color") {
                    NSColorPanel.shared.color = NSColor(appManager.inputMonitor.drawingColor)
                    NSColorPanel.shared.makeKeyAndOrderFront(nil)
                }
                .buttonStyle(.bordered)
            }
            .padding(.horizontal)
            
            if let error = recorderEngine.errorMessage {
                Text(error)
                    .foregroundColor(.red)
                    .font(.caption)
            }
        }
        .frame(minWidth: 400, minHeight: 300)
        .background(VisualEffectView(material: .hudWindow, blendingMode: .behindWindow))
        .task {
            await recorderEngine.refreshAvailableContent()
        }
        .onAppear {
            colorPanelDelegate.onColorChange = { appManager.inputMonitor.drawingColor = $0 }
        }
    }
}

class ColorPanelDelegate: NSObject, NSWindowDelegate {
    var onColorChange: ((Color) -> Void)?
    
    override init() {
        super.init()
        NSColorPanel.shared.delegate = self
    }
    
    func windowDidUpdate(_ notification: Notification) {
        if notification.object is NSColorPanel {
            onColorChange?(Color(NSColorPanel.shared.color))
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
