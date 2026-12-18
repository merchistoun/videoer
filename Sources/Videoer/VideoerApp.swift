import SwiftUI

@main
struct VideoerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var appManager = AppManager()
    
    var body: some Scene {
        WindowGroup(id: AppDelegate.mainWindowID) {
            ContentView()
                .environmentObject(appManager)
                .environmentObject(appManager.recorderEngine)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .commands {
            SidebarCommands()
            // One control window only: no File > New Window (Cmd-N).
            CommandGroup(replacing: .newItem) {}
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    static let mainWindowID = "main"
    
    /// Opens a fresh main window. Set by ContentView from SwiftUI's
    /// openWindow action (AppKit has no way to recreate a SwiftUI window).
    static var openMainWindow: (() -> Void)?
    
    func applicationWillFinishLaunching(_ notification: Notification) {
        // When run as a bare executable (`swift run`) there is no app bundle,
        // so macOS treats us as a background tool: no Dock icon, no menu bar.
        NSApp.setActivationPolicy(.regular)
    }
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.activate()
    }
    
    /// Dock icon clicked: bring the main window back, reopening it if it was
    /// closed. (The overlay panels count as visible windows, so macOS's own
    /// "reopen a window" behaviour never kicks in.)
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        NSApp.activate()
        // The overlays (and the colour picker) are panels; the main window
        // isn't. A closed SwiftUI window can linger in NSApp.windows, hidden
        // and unusable, so only count ones that are shown or minimised.
        let mainWindow = NSApp.windows.first {
            !($0 is NSPanel) && $0.canBecomeMain && ($0.isVisible || $0.isMiniaturized)
        }
        if let mainWindow {
            if mainWindow.isMiniaturized { mainWindow.deminiaturize(nil) }
            mainWindow.makeKeyAndOrderFront(nil)
        } else if let openMainWindow = Self.openMainWindow {
            openMainWindow()
        } else {
            return true // Fall back to SwiftUI's default handling.
        }
        return false
    }
}
