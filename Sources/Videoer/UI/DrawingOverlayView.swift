import SwiftUI

struct DrawingOverlayView: View {
    @ObservedObject var inputMonitor: InputMonitor
    
    var body: some View {
        ZStack {
            // Draw Path
            if !inputMonitor.dragPath.isEmpty {
                Path { path in
                    path.addLines(inputMonitor.dragPath)
                }
                .stroke(Color.red, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            }
            
            // Draw Click
            if let click = inputMonitor.clickPosition {
                Circle()
                    .fill(Color.red.opacity(0.5))
                    .frame(width: 40, height: 40)
                    .position(x: click.x, y: click.y) // Note: Coordinates might need flipping if window is flipped
                    .transition(.opacity)
            }
        }
        .edgesIgnoringSafeArea(.all)
    }
}
