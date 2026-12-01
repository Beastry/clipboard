import AppKit

/// Polls `NSPasteboard.general.changeCount`. There is no push notification for the general pasteboard.
/// The string is read only after the count changes. Plain text only; concealed items are skipped.
final class PasteboardMonitor {
    /// The Bool is `bumpExisting`: false for the launch snapshot, true for a later change.
    var onPlainText: ((String, Bool) -> Void)?

    private let pasteboard = NSPasteboard.general
    private let concealedType = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")
    private var timer: Timer?
    private var lastChangeCount: Int

    init() {
        lastChangeCount = NSPasteboard.general.changeCount
    }

    func start() {
        lastChangeCount = pasteboard.changeCount
        consume(logIgnoredChange: false, bumpExisting: false)
        let timer = Timer(timeInterval: ClipboardHistoryLimits.pollInterval, repeats: true) { [weak self] _ in
            self?.poll()
        }
        timer.tolerance = ClipboardHistoryLimits.pollTolerance
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        ClipboardLog.line("clipboard: pasteboard monitor started interval=\(ClipboardHistoryLimits.pollInterval)s")
    }

    /// Ignore the change count produced by our own pasteboard write so a paste is not stored again.
    func noteChangeCount(_ count: Int) {
        dispatchPrecondition(condition: .onQueue(.main))
        lastChangeCount = count
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func poll() {
        let count = pasteboard.changeCount
        guard count != lastChangeCount else { return }
        lastChangeCount = count
        consume(logIgnoredChange: true, bumpExisting: true)
    }

    private func consume(logIgnoredChange: Bool, bumpExisting: Bool) {
        let types = pasteboard.types ?? []
        if types.contains(concealedType) {
            ClipboardLog.line("clipboard: skipped concealed pasteboard item")
            return
        }
        guard let text = pasteboard.string(forType: .string) else {
            if logIgnoredChange {
                ClipboardLog.line("clipboard: ignored pasteboard change without plain text")
            }
            return
        }
        onPlainText?(text, bumpExisting)
    }
}
