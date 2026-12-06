import AppKit
import Carbon
import SwiftUI

/// Menu-bar clipboard history. The skeleton window is gone: launch leaves a status item and no window.
@main
enum ClipboardMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let store = ClipboardHistoryStore()
    private let session = HistorySession()
    private let monitor = PasteboardMonitor()
    private let hotKey = GlobalHotKey()

    private var panel: NSPanel?
    private var statusItem: NSStatusItem?
    private var statusMenu: NSMenu?
    private var keyMonitor: Any?
    private var activationObserver: NSObjectProtocol?
    private var lastOtherApp: NSRunningApplication?
    private var suppressFocusReturn = false
    private var pasteInFlight = false
    private var ignoreResignUntil = Date.distantPast

    func applicationDidFinishLaunching(_ notification: Notification) {
        store.load()
        refreshAccessibility()
        rememberFrontmostAppIfOther()
        observeActivations()
        makePanel()
        makeStatusItem()
        startMonitor()
        registerHotKey()
        installKeyMonitor()

        let hotKeyState = session.hotKeyFailureStatus == nil ? "ok" : "failed"
        let accessState = session.accessibilityTrusted ? "trusted" : "not-trusted"
        ClipboardLog.line("clipboard: ready items=\(store.items.count) hotkey=\(hotKeyState) accessibility=\(accessState)")
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        refreshAccessibility()
    }

    func applicationDidResignActive(_ notification: Notification) {
        guard Date() >= ignoreResignUntil else { return }
        guard let panel, panel.isVisible else { return }
        suppressFocusReturn = true
        panel.close()
        suppressFocusReturn = false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationWillTerminate(_ notification: Notification) {
        let saved = store.flush()
        ClipboardLog.line("clipboard: quit historySaved=\(saved) count=\(store.items.count)")
        monitor.stop()
        hotKey.unregister()
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
        }
        if let activationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(activationObserver)
        }
    }

    func windowWillClose(_ notification: Notification) {
        guard let panel, (notification.object as? NSPanel) === panel else { return }
        session.confirmingClear = false
        guard !suppressFocusReturn else { return }
        PasteService.handOff(to: lastOtherApp)
    }

    private func makePanel() {
        let panel = KeyablePanel(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 560),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        panel.title = "Clipboard"
        panel.subtitle = "Provisional name · 暂定名"
        panel.titlebarSeparatorStyle = .line
        panel.isReleasedWhenClosed = false
        panel.isRestorable = false
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentMinSize = NSSize(width: 340, height: 380)
        panel.contentMaxSize = NSSize(width: 520, height: 720)
        panel.setContentSize(NSSize(width: 400, height: 560))
        panel.delegate = self
        panel.contentViewController = NSHostingController(
            rootView: HistoryPanelView(
                store: store,
                session: session,
                onPaste: { [weak self] item in
                    self?.paste(item)
                },
                onClear: { [weak self] in
                    self?.store.clear()
                    self?.session.searchText = ""
                    self?.session.selectedID = nil
                },
                onQuit: {
                    NSApp.terminate(nil)
                },
                onRequestPermission: { [weak self] in
                    self?.requestPermission()
                },
                onOpenSettings: { [weak self] in
                    self?.openSettings()
                }
            )
        )
        self.panel = panel
    }

    private func makeStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = statusImage()
        item.button?.imagePosition = .imageOnly
        item.button?.toolTip = "Clipboard (Control-Option-V)"
        item.button?.target = self
        item.button?.action = #selector(statusItemClicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        statusItem = item
        if item.button == nil {
            ClipboardLog.line("clipboard: status item unavailable")
        }
    }

    private func startMonitor() {
        monitor.onPlainText = { [weak self] text, bumpExisting in
            self?.store.record(text: text, bumpExisting: bumpExisting)
        }
        monitor.start()
    }

    private func registerHotKey() {
        hotKey.onPress = { [weak self] in
            self?.toggle(anchor: .mouse)
        }
        let status = hotKey.registerControlOptionV()
        if status == noErr {
            session.hotKeyFailureStatus = nil
            ClipboardLog.line("clipboard: hotkey registered control-option-v")
        } else {
            session.hotKeyFailureStatus = Int(status)
            ClipboardLog.line("clipboard: hotkey register failed status=\(status)")
        }
    }

    private func installKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handleKey(event) ?? event
        }
    }

    private func observeActivations() {
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self else { return }
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
                return
            }
            guard !self.isUs(app) else { return }
            self.lastOtherApp = app
        }
    }

    private func rememberFrontmostAppIfOther() {
        guard let front = NSWorkspace.shared.frontmostApplication, !isUs(front) else { return }
        lastOtherApp = front
    }

    private func isUs(_ app: NSRunningApplication) -> Bool {
        app.processIdentifier == ProcessInfo.processInfo.processIdentifier
    }

    @objc private func statusItemClicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            popStatusMenu()
            return
        }
        toggle(anchor: .statusItem)
    }

    @objc private func openFromMenu() {
        show(anchor: .statusItem)
    }

    @objc private func quitFromMenu() {
        NSApp.terminate(nil)
    }

    private func popStatusMenu() {
        guard let button = statusItem?.button else {
            ClipboardLog.line("clipboard: status menu unavailable")
            return
        }
        let menu = NSMenu()
        let open = menu.addItem(withTitle: "Open History", action: #selector(openFromMenu), keyEquivalent: "")
        open.target = self
        menu.addItem(.separator())
        let quit = menu.addItem(withTitle: "Quit", action: #selector(quitFromMenu), keyEquivalent: "")
        quit.target = self
        statusMenu = menu
        menu.popUp(positioning: nil, at: .zero, in: button)
    }

    private func toggle(anchor: PanelAnchor) {
        guard let panel else { return }
        if panel.isVisible {
            panel.close()
        } else {
            show(anchor: anchor)
        }
    }

    private func show(anchor: PanelAnchor, resetNotices: Bool = true) {
        guard let panel else {
            ClipboardLog.line("clipboard: history panel unavailable")
            return
        }
        refreshAccessibility()
        if resetNotices {
            session.pasteBlocked = false
            session.noPreviousApp = false
            session.activationFailed = false
            session.keyEventFailed = false
            session.pasteboardWriteFailed = false
            session.settingsOpenFailed = false
            session.confirmingClear = false
            session.searchText = ""
            // Latest copy, which may sit below pinned rows. Return still pastes this row.
            session.selectedID = ClipboardHistoryOrder.mostRecentlyCopied(in: store.items)?.id
        }
        position(anchor: anchor)
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
        session.focusSearchToken += 1
    }

    private func position(anchor: PanelAnchor) {
        guard let panel else { return }
        switch anchor {
        case .statusItem:
            guard let button = statusItem?.button, let buttonWindow = button.window else {
                centerOnMouseScreen()
                return
            }
            let rectOnScreen = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
            let size = panel.frame.size
            var origin = NSPoint(
                x: rectOnScreen.midX - size.width / 2,
                y: rectOnScreen.minY - size.height - 8
            )
            if let screen = buttonWindow.screen ?? NSScreen.main {
                let visible = screen.visibleFrame
                if origin.y < visible.minY {
                    origin.y = rectOnScreen.maxY + 8
                }
                origin = clamped(origin, size: size, screen: screen)
            }
            panel.setFrameOrigin(origin)
        case .mouse:
            centerOnMouseScreen()
        }
    }

    private func centerOnMouseScreen() {
        guard let panel else { return }
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main
        guard let screen else { return }
        let size = panel.frame.size
        let visible = screen.visibleFrame
        let origin = NSPoint(
            x: visible.midX - size.width / 2,
            y: visible.midY - size.height / 2
        )
        panel.setFrameOrigin(clamped(origin, size: size, screen: screen))
    }

    private func clamped(_ origin: NSPoint, size: NSSize, screen: NSScreen) -> NSPoint {
        let visible = screen.visibleFrame
        var x = origin.x
        var y = origin.y
        if x < visible.minX + 8 {
            x = visible.minX + 8
        }
        if x + size.width > visible.maxX - 8 {
            x = visible.maxX - size.width - 8
        }
        if y < visible.minY + 8 {
            y = visible.minY + 8
        }
        if y + size.height > visible.maxY - 8 {
            y = visible.maxY - size.height - 8
        }
        return NSPoint(x: x, y: y)
    }

    private func handleKey(_ event: NSEvent) -> NSEvent? {
        guard let panel, panel.isVisible else { return event }
        if event.modifierFlags.contains(.command) {
            return event
        }
        if session.confirmingClear {
            if event.keyCode == UInt16(kVK_Escape) {
                session.confirmingClear = false
                return nil
            }
            if event.keyCode == UInt16(kVK_Return) || event.keyCode == UInt16(kVK_ANSI_KeypadEnter) {
                return nil
            }
            return event
        }
        // While an input method is composing, Return confirms the candidate and Esc
        // cancels the composition. Do not paste or close the panel on those keys.
        if inputMethodIsComposing(in: panel) {
            return event
        }
        switch event.keyCode {
        case UInt16(kVK_Escape):
            panel.close()
            return nil
        case UInt16(kVK_Return), UInt16(kVK_ANSI_KeypadEnter):
            pasteSelection()
            return nil
        case UInt16(kVK_UpArrow):
            moveSelection(-1)
            return nil
        case UInt16(kVK_DownArrow):
            moveSelection(1)
            return nil
        default:
            return event
        }
    }

    private var visibleItems: [ClipboardItem] {
        ClipboardHistorySearch.filtered(store.items, query: session.searchText)
    }

    /// True when the field editor has marked text (for example pinyin that is not committed yet).
    /// `hasMarkedText()` is on `NSTextInputClient`, which the field editor (`NSTextView`) adopts.
    /// `NSText` itself does not declare that method.
    private func inputMethodIsComposing(in panel: NSPanel) -> Bool {
        guard let client = panel.firstResponder as? NSTextInputClient else { return false }
        return client.hasMarkedText()
    }

    private func moveSelection(_ delta: Int) {
        let items = visibleItems
        guard !items.isEmpty else {
            session.selectedID = nil
            return
        }
        let next: Int
        if let current = items.firstIndex(where: { $0.id == session.selectedID }) {
            next = min(max(current + delta, 0), items.count - 1)
        } else {
            next = delta < 0 ? items.count - 1 : 0
        }
        session.selectedID = items[next].id
    }

    private func pasteSelection() {
        let items = visibleItems
        guard let id = ClipboardHistorySearch.alignedSelection(current: session.selectedID, in: items),
              let item = items.first(where: { $0.id == id }) else {
            return
        }
        session.selectedID = id
        paste(item)
    }

    private func paste(_ item: ClipboardItem) {
        guard !pasteInFlight else { return }
        refreshAccessibility()
        guard let changeCount = PasteService.placeOnPasteboard(item.text) else {
            session.pasteboardWriteFailed = true
            ClipboardLog.line("clipboard: pasteboard write failed")
            return
        }
        monitor.noteChangeCount(changeCount)
        session.pasteboardWriteFailed = false

        if !session.accessibilityTrusted {
            session.pasteBlocked = true
            session.noPreviousApp = false
            session.activationFailed = false
            session.keyEventFailed = false
            ClipboardLog.line("clipboard: paste blocked accessibility=not-trusted")
            return
        }

        guard let target = lastOtherApp, !target.isTerminated else {
            session.pasteBlocked = false
            session.noPreviousApp = true
            ClipboardLog.line("clipboard: paste failed reason=no-previous-app")
            return
        }

        pasteInFlight = true
        session.pasteBlocked = false
        session.noPreviousApp = false
        session.activationFailed = false
        session.keyEventFailed = false
        ignoreResignUntil = Date().addingTimeInterval(0.6)
        suppressFocusReturn = true
        panel?.close()
        suppressFocusReturn = false

        let handedOff = PasteService.handOff(to: target)
        ClipboardLog.line("clipboard: paste handedOff=\(handedOff)")
        guard handedOff else {
            pasteInFlight = false
            session.activationFailed = true
            show(anchor: .mouse, resetNotices: false)
            return
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + ClipboardHistoryLimits.pasteActivationDelay) { [weak self] in
            let posted = PasteService.postCommandV()
            ClipboardLog.line("clipboard: paste keyEvent=\(posted)")
            guard let self else { return }
            self.pasteInFlight = false
            guard !posted else { return }
            self.session.keyEventFailed = true
            self.show(anchor: .mouse, resetNotices: false)
        }
    }

    private func requestPermission() {
        let trusted = PasteService.requestAccessibilityPrompt()
        session.accessibilityTrusted = trusted
        if trusted {
            session.pasteBlocked = false
        }
        ClipboardLog.line("clipboard: accessibility prompt requested trusted=\(trusted)")
    }

    private func openSettings() {
        let opened = PasteService.openAccessibilitySettings()
        session.settingsOpenFailed = !opened
        ClipboardLog.line("clipboard: accessibility settings opened=\(opened)")
    }

    private func refreshAccessibility() {
        let trusted = PasteService.isAccessibilityTrusted
        session.accessibilityTrusted = trusted
        if trusted {
            session.pasteBlocked = false
        }
    }

    private func statusImage() -> NSImage {
        let config = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        for name in ["clipboard", "list.clipboard", "doc.on.doc"] {
            if let image = NSImage(systemSymbolName: name, accessibilityDescription: "Clipboard")?
                .withSymbolConfiguration(config) {
                image.isTemplate = true
                return image
            }
        }
        let fallback = NSImage(size: NSSize(width: 18, height: 18))
        fallback.lockFocus()
        NSColor.labelColor.setStroke()
        let path = NSBezierPath(roundedRect: NSRect(x: 3, y: 3, width: 12, height: 12), xRadius: 2, yRadius: 2)
        path.lineWidth = 1.4
        path.stroke()
        fallback.unlockFocus()
        fallback.isTemplate = true
        return fallback
    }
}

private enum PanelAnchor {
    case statusItem
    case mouse
}

private final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
