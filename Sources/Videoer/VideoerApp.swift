import SwiftUI

@main
struct VideoerApp: App {
    @StateObject private var appManager = AppManager()
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appManager)
                .environmentObject(appManager.recorderEngine)
                .task {
                    await appManager.recorderEngine.refreshAvailableContent()
                }
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .commands {
            SidebarCommands()
        }
    }
}
