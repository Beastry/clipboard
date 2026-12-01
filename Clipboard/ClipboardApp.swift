import AppKit
import SwiftUI

/// Local-build skeleton. This app does not read or store clipboard contents.
@main
enum ClipboardMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        app.run()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let window = NSWindow(
            contentRect: NSRect(x: 240, y: 240, width: 480, height: 280),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Clipboard"
        window.contentViewController = NSHostingController(rootView: ContentView())
        window.setContentSize(NSSize(width: 480, height: 280))
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        NSApplication.shared.activate()
        self.window = window

        let frame = NSStringFromRect(window.frame)
        NSLog("clipboard-skeleton: window appeared frame=%@", frame)
        fputs("clipboard-skeleton: window appeared frame=\(frame)\n", stderr)
        fflush(stderr)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
