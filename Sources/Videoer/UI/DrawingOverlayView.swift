import SwiftUI

struct DrawingOverlayView: View {
    @ObservedObject var inputMonitor: InputMonitor
    
    var body: some View {
        ZStack {
            // Draw Path (only when Shift is held)
            if inputMonitor.isShiftHeld && !inputMonitor.dragPath.isEmpty {
                Path { path in
                    path.addLines(inputMonitor.dragPath)
                }
                .stroke(Color.green, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            }
            
            // Draw Click (only when Shift is held)
            if inputMonitor.isShiftHeld, let click = inputMonitor.clickPosition {
                Circle()
                    .fill(Color.green.opacity(0.5))
                    .frame(width: 40, height: 40)
                    .position(x: click.x, y: click.y)
                    .transition(.opacity)
            }
        }
        .edgesIgnoringSafeArea(.all)
    }
}
