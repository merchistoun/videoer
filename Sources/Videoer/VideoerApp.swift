import SwiftUI

@main
struct VideoerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var appManager = AppManager()
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appManager)
                .environmentObject(appManager.recorderEngine)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .commands {
            SidebarCommands()
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        // When run as a bare executable (`swift run`) there is no app bundle,
        // so macOS treats us as a background tool: no Dock icon, no menu bar.
        NSApp.setActivationPolicy(.regular)
    }
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.activate()
    }
    
    /// Dock icon clicked: bring the main window to the front.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        NSApp.activate()
        // The overlays (and the colour picker) are panels; the main window isn't.
        let mainWindows = NSApp.windows.filter { !($0 is NSPanel) && $0.canBecomeMain }
        guard !mainWindows.isEmpty else {
            return true // Window was closed: let SwiftUI open a new one.
        }
        for window in mainWindows {
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
        }
        return false
    }
}
