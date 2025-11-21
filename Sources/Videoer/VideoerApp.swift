import SwiftUI

@main
struct VideoerApp: App {
    @StateObject private var appManager = AppManager()
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appManager)
                .environmentObject(appManager.recorderEngine)
                .environmentObject(appManager.cameraManager)
                .onAppear {
                    appManager.showOverlay()
                }
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            SidebarCommands()
        }
    }
}
