import SwiftUI
import AVFoundation
import AppKit

struct ContentView: View {
    @EnvironmentObject var appManager: AppManager
    @EnvironmentObject var recorderEngine: RecorderEngine
    @Environment(\.openWindow) private var openWindow
    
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
                .padding(.horizontal, 40) // Match the slider below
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
                    NSColorPanel.shared.delegate = colorPanelDelegate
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
            // Lets the Dock icon reopen this window after it has been closed.
            let openWindow = openWindow
            AppDelegate.openMainWindow = { openWindow(id: AppDelegate.mainWindowID) }
            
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

    // Note: don't touch NSColorPanel.shared in init. This object is created as
    // @State during a SwiftUI view update, and instantiating the shared colour
    // panel there triggers a nested SwiftUI render, which crashes (macOS 27+).
    // The delegate is attached lazily when the panel is first opened.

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
        let visualEffectView = DraggableVisualEffectView()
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

/// The main window's background. Clicking any empty part of the window (not a
/// control) drags the window, using ManualWindowDrag rather than the system
/// title-bar drag, which jumps between displays on macOS 27.
final class DraggableVisualEffectView: NSVisualEffectView {
    private var windowDrag = ManualWindowDrag()
    /// Catches drags on the (hidden) title bar strip, which sits above the
    /// content and never passes its clicks down to this view.
    private var titleBarMonitor: Any?
    
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let titleBarMonitor { NSEvent.removeMonitor(titleBarMonitor) }
        titleBarMonitor = nil
        guard let window else { return }
        // Turn off the system drag (including the hidden title bar strip).
        window.isMovable = false
        titleBarMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self] event in
            self?.handleTitleBar(event) ?? event
        }
    }
    
    /// Returns nil to swallow events that belong to a title bar drag.
    private func handleTitleBar(_ event: NSEvent) -> NSEvent? {
        guard let window, event.window === window else { return event }
        switch event.type {
        case .leftMouseDown:
            let inTitleBar = event.locationInWindow.y >= window.contentLayoutRect.maxY
            // Leave the close / minimise / zoom buttons alone.
            let hit = window.contentView?.superview?.hitTest(event.locationInWindow)
            guard inTitleBar, !(hit is NSButton) else { return event }
            windowDrag.begin(window)
            return nil
        case .leftMouseDragged where windowDrag.isDragging:
            windowDrag.drag(window)
            return nil
        case .leftMouseUp where windowDrag.isDragging:
            windowDrag.end()
            return nil
        default:
            return event
        }
    }
    
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    
    // Drags on empty parts of the window background.
    override func mouseDown(with event: NSEvent) {
        if let window { windowDrag.begin(window) }
    }
    
    override func mouseDragged(with event: NSEvent) {
        if let window { windowDrag.drag(window) }
    }
    
    override func mouseUp(with event: NSEvent) {
        windowDrag.end()
    }
}
