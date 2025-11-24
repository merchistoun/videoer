import SwiftUI
import Combine
import AppKit

struct DrawingOverlayView: View {
    @ObservedObject var monitor: InputMonitor
    let screenFrameProvider: () -> CGRect
    
    var body: some View {
        ZStack {
            // Draw Paths (only when Shift is held)
            if monitor.isShiftHeld && !monitor.drawingPaths.isEmpty {
                ForEach(monitor.drawingPaths.indices, id: \.self) { pathIndex in
                    let pathPoints = monitor.drawingPaths[pathIndex]
                    let transformedPath = pathPoints.map(convertToLocalPoint)
                    Path { path in
                        path.addLines(transformedPath)
                    }
                    .stroke(Color(monitor.drawingColor), style: StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round))
                }
            }
        }
        .id(monitor.drawingPaths.flatMap { $0 }.count) // Force redraw when paths change
        .background(Color.clear)
        .ignoresSafeArea()
        .contentShape(Rectangle()) // ensure gestures cover full surface
    }
    
    private func convertToLocalPoint(_ point: CGPoint) -> CGPoint {
        let frame = screenFrameProvider()
        // CGEvent locations are in a bottom-left origin space; SwiftUI's
        // coordinate system for the view is top-left. Translate into the
        // screen's local coordinates and flip the y-axis.
        let localX = point.x - frame.minX
        let localYFromBottom = point.y - frame.minY
        let flippedY = frame.height - localYFromBottom
        return CGPoint(x: localX, y: flippedY)
    }
    
    private func convertToGlobalPoint(_ point: CGPoint) -> CGPoint {
        // Convert from view (top-left origin) back to global screen coordinates (bottom-left origin)
        let frame = screenFrameProvider()
        let globalX = frame.minX + point.x
        let globalY = frame.maxY - point.y
        return CGPoint(x: globalX, y: globalY)
    }
}
