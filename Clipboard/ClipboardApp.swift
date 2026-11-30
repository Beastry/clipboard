import SwiftUI

/// Local-build skeleton. This app does not read or store clipboard contents.
@main
struct ClipboardApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .defaultSize(width: 480, height: 280)
        .windowResizability(.contentMinSize)
    }
}
