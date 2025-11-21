import SwiftUI
import Combine
import AppKit

struct DrawingOverlayView: View {
    @ObservedObject var monitor: InputMonitor
    let screenFrameProvider: () -> CGRect
    
    var body: some View {
        ZStack {
            // Draw Path (only when Shift is held)
            if monitor.isShiftHeld && !monitor.dragPath.isEmpty {
                let transformedPath = monitor.dragPath.map(convertToLocalPoint)
                Path { path in
                    path.addLines(transformedPath)
                }
                .stroke(Color.blue, style: StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round))
            }
            // Draw Click (only when Shift is held)
            if monitor.isShiftHeld, let click = monitor.clickPosition {
                let transformedClick = convertToLocalPoint(click)
                Circle()
                    .fill(Color.blue.opacity(0.5))
                    .frame(width: 40, height: 40)
                    .position(x: transformedClick.x, y: transformedClick.y)
                    .transition(.opacity)
            }
        }
        .id(monitor.dragPath.count) // Force redraw when path changes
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
