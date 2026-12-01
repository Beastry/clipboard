import Foundation

/// Logs must never include pasteboard text. Pass only counts, statuses, and fixed phrases.
enum ClipboardLog {
    static func line(_ message: String) {
        NSLog("%@", message)
        fputs(message + "\n", stderr)
        fflush(stderr)
    }
}

/// Scale assumptions for this MVP. The panel reads `items` from memory.
/// Opening it does not read the history file. See README "History design and scale".
enum ClipboardHistoryLimits {
    static let maxItems = 200
    static let maxUTF8Bytes = 64 * 1024
    static let pollInterval: TimeInterval = 0.5
    static let pollTolerance: TimeInterval = 0.15
    /// Fixed wait after activation handoff, not a measured real-Mac tuning result.
    static let pasteActivationDelay: TimeInterval = 0.15
}

enum ClipboardPaths {
    static func historyFileURL() -> URL {
        let name = Bundle.main.bundleIdentifier ?? "app.beastry.clipboard"
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
                .appendingPathComponent("Library/Application Support", isDirectory: true)
        return base
            .appendingPathComponent(name, isDirectory: true)
            .appendingPathComponent("history.json", isDirectory: false)
    }
}

struct ClipboardItem: Identifiable, Equatable, Sendable {
    var id: UUID
    var text: String
    var copiedAt: Date
    var truncated: Bool
}

extension ClipboardItem: Codable {
    private enum CodingKeys: String, CodingKey {
        case id, text, copiedAt, truncated
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        text = try container.decode(String.self, forKey: .text)
        copiedAt = try container.decode(Date.self, forKey: .copiedAt)
        truncated = try container.decodeIfPresent(Bool.self, forKey: .truncated) ?? false
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(text, forKey: .text)
        try container.encode(copiedAt, forKey: .copiedAt)
        try container.encode(truncated, forKey: .truncated)
    }
}

private struct HistoryDocument: Codable {
    var version: Int
    var items: [ClipboardItem]
}

enum HistoryPersistence {
    static func write(items: [ClipboardItem], to url: URL) -> Bool {
        let document = HistoryDocument(version: 1, items: items)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            let data = try encoder.encode(document)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try data.write(to: url, options: .atomic)
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o600],
                ofItemAtPath: url.path
            )
            return true
        } catch {
            return false
        }
    }

    /// Returns nil when the bytes are not a version-1 history document.
    /// Callers must not log `data` or the decoded text.
    static func decode(_ data: Data) -> [ClipboardItem]? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let document = try? decoder.decode(HistoryDocument.self, from: data),
              document.version == 1 else {
            return nil
        }
        return document.items
    }
}

final class ClipboardHistoryStore: ObservableObject {
    @Published private(set) var items: [ClipboardItem] = []

    let fileURL: URL
    private let ioQueue = DispatchQueue(label: "app.beastry.clipboard.history", qos: .utility)

    init(fileURL: URL = ClipboardPaths.historyFileURL()) {
        self.fileURL = fileURL
    }

    func load() {
        dispatchPrecondition(condition: .onQueue(.main))
        let fm = FileManager.default
        guard fm.fileExists(atPath: fileURL.path) else {
            items = []
            ClipboardLog.line("clipboard: history loaded count=0")
            return
        }
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = HistoryPersistence.decode(data) else {
            moveAsideUnreadableFile()
            items = []
            ClipboardLog.line("clipboard: history file unreadable; moved aside without reading it into the log")
            return
        }
        let normalized = Self.normalized(decoded)
        items = normalized
        ClipboardLog.line("clipboard: history loaded count=\(items.count)")
        if normalized.count != decoded.count {
            scheduleSave()
        }
    }

    /// `bumpExisting` is false for the pasteboard snapshot taken at launch, so opening the app
    /// does not rewrite the timestamp of a string that is already stored.
    func record(text: String, at date: Date = Date(), bumpExisting: Bool = true) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let bounded = Self.bounded(text)
        guard !bounded.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }

        if let index = items.firstIndex(where: { $0.text == bounded.text }) {
            guard bumpExisting else { return }
            let existing = items.remove(at: index)
            items.insert(
                ClipboardItem(
                    id: existing.id,
                    text: bounded.text,
                    copiedAt: date,
                    truncated: bounded.truncated
                ),
                at: 0
            )
        } else {
            items.insert(
                ClipboardItem(
                    id: UUID(),
                    text: bounded.text,
                    copiedAt: date,
                    truncated: bounded.truncated
                ),
                at: 0
            )
            if items.count > ClipboardHistoryLimits.maxItems {
                items.removeLast(items.count - ClipboardHistoryLimits.maxItems)
            }
        }
        scheduleSave()
        ClipboardLog.line("clipboard: history updated count=\(items.count)")
    }

    func clear() {
        dispatchPrecondition(condition: .onQueue(.main))
        items = []
        let saved = flush()
        ClipboardLog.line("clipboard: history cleared saved=\(saved)")
    }

    @discardableResult
    func flush() -> Bool {
        dispatchPrecondition(condition: .onQueue(.main))
        let snapshot = items
        let url = fileURL
        var saved = false
        ioQueue.sync {
            saved = HistoryPersistence.write(items: snapshot, to: url)
        }
        if !saved {
            ClipboardLog.line("clipboard: history save failed")
        }
        return saved
    }

    static func bounded(_ text: String) -> (text: String, truncated: Bool) {
        let data = Data(text.utf8)
        if data.count <= ClipboardHistoryLimits.maxUTF8Bytes {
            return (text, false)
        }
        var end = ClipboardHistoryLimits.maxUTF8Bytes
        while end > 0 {
            let byte = data[end]
            let isContinuation = (byte & 0xC0) == 0x80
            if !isContinuation {
                break
            }
            end -= 1
        }
        if end == 0 {
            return ("", true)
        }
        let prefix = String(decoding: data.prefix(end), as: UTF8.self)
        return (prefix, true)
    }

    private func scheduleSave() {
        let snapshot = items
        let url = fileURL
        ioQueue.async {
            let saved = HistoryPersistence.write(items: snapshot, to: url)
            if !saved {
                DispatchQueue.main.async {
                    ClipboardLog.line("clipboard: history save failed")
                }
            }
        }
    }

    private func moveAsideUnreadableFile() {
        let destination = fileURL.appendingPathExtension("unreadable")
        let fm = FileManager.default
        if fm.fileExists(atPath: destination.path) {
            try? fm.removeItem(at: destination)
        }
        do {
            try fm.moveItem(at: fileURL, to: destination)
        } catch {
            ClipboardLog.line("clipboard: could not move unreadable history file aside")
        }
    }

    private static func normalized(_ items: [ClipboardItem]) -> [ClipboardItem] {
        let sorted = items.sorted { lhs, rhs in
            if lhs.copiedAt != rhs.copiedAt {
                return lhs.copiedAt > rhs.copiedAt
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }
        var seen = Set<String>()
        var result: [ClipboardItem] = []
        result.reserveCapacity(min(sorted.count, ClipboardHistoryLimits.maxItems))
        for item in sorted {
            if seen.insert(item.text).inserted {
                result.append(item)
            }
            if result.count == ClipboardHistoryLimits.maxItems {
                break
            }
        }
        return result
    }
}
