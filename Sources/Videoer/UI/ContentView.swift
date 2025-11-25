import SwiftUI
import AVFoundation
import AppKit

struct ContentView: View {
    @EnvironmentObject var appManager: AppManager
    @EnvironmentObject var recorderEngine: RecorderEngine
    
    @State private var colorPanelDelegate = ColorPanelDelegate()
    @State private var currentDrawingColor: Color = .blue
    @State private var hasActivatedWindow = false
    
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
            
            VStack(alignment: .leading) {
                Text("Camera Size: \(Int(recorderEngine.cameraOverlayScale * 100))%")
                    .padding(.leading, 40)
                Slider(value: $recorderEngine.cameraOverlayScale, in: 0.1...1.0, step: 0.05)
                    .padding(.horizontal, 40)
            }
            
            HStack {
                Text("Drawing Color:")
                Circle()
                    .fill(currentDrawingColor)
                    .frame(width: 20, height: 20)
                Button("Choose Color") {
                    NSColorPanel.shared.color = NSColor(appManager.inputMonitor.drawingColor)
                    NSColorPanel.shared.makeKeyAndOrderFront(nil)
                }
                .buttonStyle(.bordered)
            }
            
            if let error = recorderEngine.errorMessage {
                Text(error)
                    .foregroundColor(.red)
                    .font(.caption)
            }
            
            if let inputError = appManager.inputMonitor.errorMessage {
                Text(inputError)
                    .foregroundColor(.red)
                    .font(.caption)
            }
        }
        .frame(width: 400, height: 300)
        .background(VisualEffectView(material: .hudWindow, blendingMode: .behindWindow))
        .onAppear {
            currentDrawingColor = appManager.inputMonitor.drawingColor
            colorPanelDelegate.onColorChange = { 
                self.currentDrawingColor = $0
                self.appManager.inputMonitor.drawingColor = $0
            }
            
            if !hasActivatedWindow {
                hasActivatedWindow = true
                // Bring the app window to the front once it has appeared.
                DispatchQueue.main.async {
                    NSApp.activate(ignoringOtherApps: true)
                    NSApp.windows.first(where: { $0.isVisible })?.makeKeyAndOrderFront(nil)
                }
            }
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
