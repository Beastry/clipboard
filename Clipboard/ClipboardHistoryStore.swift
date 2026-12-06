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
/// Opening it does not read the history file. Search filters this array in memory.
/// Order and the 200-item cap are `ClipboardHistoryOrder`. See README "Pinning / 钉住".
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
    /// Missing in history files written before pinning. Those items load unpinned.
    var pinned: Bool = false
    /// Set when the user pins the item. Nil while unpinned. Not updated on recopy.
    var pinnedAt: Date? = nil
}

extension ClipboardItem: Codable {
    private enum CodingKeys: String, CodingKey {
        case id, text, copiedAt, truncated, pinned, pinnedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        text = try container.decode(String.self, forKey: .text)
        copiedAt = try container.decode(Date.self, forKey: .copiedAt)
        truncated = try container.decodeIfPresent(Bool.self, forKey: .truncated) ?? false
        pinned = try container.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
        pinnedAt = try container.decodeIfPresent(Date.self, forKey: .pinnedAt)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(text, forKey: .text)
        try container.encode(copiedAt, forKey: .copiedAt)
        try container.encode(truncated, forKey: .truncated)
        try container.encode(pinned, forKey: .pinned)
        try container.encodeIfPresent(pinnedAt, forKey: .pinnedAt)
    }
}

/// Version stays 1. Pin fields are optional on each item so older files still decode.
private struct HistoryDocument: Codable {
    var version: Int
    var items: [ClipboardItem]
}

/// Display order and the 200-item cap. Pinned items are never deleted.
///
/// Order: pinned items first, most recently pinned first (`pinnedAt`, else `copiedAt`);
/// then unpinned items, newest `copiedAt` first. Equal timestamps: smaller `id.uuidString` first.
///
/// The cap is the total list size (`ClipboardHistoryLimits.maxItems`). Pinned items occupy slots.
/// A new distinct string is stored only while fewer than that many items are pinned. At the cap,
/// the last unpinned row is removed. If that many items are already pinned, the new string is not
/// stored and no row is deleted. A file that already contains more pinned items than the cap keeps
/// every pinned item.
enum ClipboardHistoryOrder {
    static func pinnedCount(_ items: [ClipboardItem]) -> Int {
        items.reduce(0) { $0 + ($1.pinned ? 1 : 0) }
    }

    static func ordered(_ items: [ClipboardItem]) -> [ClipboardItem] {
        items.map { sanitized($0) }.sorted { comesBefore($0, $1) }
    }

    /// Total size `ClipboardHistoryLimits.maxItems`, unless pinned items alone exceed it.
    static func capped(_ items: [ClipboardItem]) -> [ClipboardItem] {
        let orderedItems = ordered(items)
        var pinned: [ClipboardItem] = []
        var unpinned: [ClipboardItem] = []
        pinned.reserveCapacity(orderedItems.count)
        unpinned.reserveCapacity(orderedItems.count)
        for item in orderedItems {
            if item.pinned {
                pinned.append(item)
            } else {
                unpinned.append(item)
            }
        }
        if pinned.count >= ClipboardHistoryLimits.maxItems {
            return pinned
        }
        let room = ClipboardHistoryLimits.maxItems - pinned.count
        if unpinned.count > room {
            unpinned.removeSubrange(room..<unpinned.count)
        }
        return pinned + unpinned
    }

    /// Drops duplicate stored strings, then applies `capped`.
    static func normalized(_ items: [ClipboardItem]) -> [ClipboardItem] {
        var best: [String: ClipboardItem] = [:]
        best.reserveCapacity(items.count)
        for item in items {
            if let existing = best[item.text] {
                best[item.text] = preferredDuplicate(existing, item)
            } else {
                best[item.text] = item
            }
        }
        return capped(Array(best.values))
    }

    /// Latest `copiedAt`. Equal times: the smaller UUID string, matching `comesBefore`.
    static func mostRecentlyCopied(in items: [ClipboardItem]) -> ClipboardItem? {
        items.max { lhs, rhs in
            if lhs.copiedAt != rhs.copiedAt {
                return lhs.copiedAt < rhs.copiedAt
            }
            return lhs.id.uuidString > rhs.id.uuidString
        }
    }

    private static func sanitized(_ item: ClipboardItem) -> ClipboardItem {
        var item = item
        if item.pinned {
            if item.pinnedAt == nil {
                item.pinnedAt = item.copiedAt
            }
        } else {
            item.pinnedAt = nil
        }
        return item
    }

    private static func comesBefore(_ lhs: ClipboardItem, _ rhs: ClipboardItem) -> Bool {
        if lhs.pinned != rhs.pinned {
            return lhs.pinned && !rhs.pinned
        }
        if lhs.pinned {
            let left = lhs.pinnedAt ?? lhs.copiedAt
            let right = rhs.pinnedAt ?? rhs.copiedAt
            if left != right {
                return left > right
            }
        } else if lhs.copiedAt != rhs.copiedAt {
            return lhs.copiedAt > rhs.copiedAt
        }
        return lhs.id.uuidString < rhs.id.uuidString
    }

    /// Keeps the newer copy's id and timestamp. If either duplicate is pinned, the result stays pinned
    /// and keeps the later pin time. Used only when a file contains the same stored string twice.
    private static func preferredDuplicate(_ a: ClipboardItem, _ b: ClipboardItem) -> ClipboardItem {
        let primary = isNewerCopy(a, b) ? a : b
        let secondary = primary.id == a.id ? b : a
        var result = primary
        let pinCandidates = [primary, secondary].filter { $0.pinned }
        if let winner = pinCandidates.max(by: { lhs, rhs in
            let left = lhs.pinnedAt ?? lhs.copiedAt
            let right = rhs.pinnedAt ?? rhs.copiedAt
            if left != right {
                return left < right
            }
            return lhs.id.uuidString > rhs.id.uuidString
        }) {
            result.pinned = true
            result.pinnedAt = winner.pinnedAt ?? winner.copiedAt
        } else {
            result.pinned = false
            result.pinnedAt = nil
        }
        result.truncated = primary.truncated || secondary.truncated
        return result
    }

    private static func isNewerCopy(_ a: ClipboardItem, _ b: ClipboardItem) -> Bool {
        if a.copiedAt != b.copiedAt {
            return a.copiedAt > b.copiedAt
        }
        return a.id.uuidString < b.id.uuidString
    }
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
            ClipboardLog.line("clipboard: history loaded count=0 pinnedCount=0")
            return
        }
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = HistoryPersistence.decode(data) else {
            moveAsideUnreadableFile()
            items = []
            ClipboardLog.line("clipboard: history file unreadable; moved aside without reading it into the log")
            return
        }
        let normalized = ClipboardHistoryOrder.normalized(decoded)
        items = normalized
        let pinnedCount = ClipboardHistoryOrder.pinnedCount(items)
        ClipboardLog.line("clipboard: history loaded count=\(items.count) pinnedCount=\(pinnedCount)")
        if normalized != decoded {
            ClipboardLog.line("clipboard: history normalized from=\(decoded.count) to=\(items.count)")
            scheduleSave()
        }
    }

    /// `bumpExisting` is false for the pasteboard snapshot taken at launch, so opening the app
    /// does not rewrite the timestamp or pin state of a string that is already stored.
    /// Recopying a stored string keeps its id and pin. A new string at the cap evicts only the
    /// oldest unpinned item. If pinned items already fill the cap, the new string is not stored.
    func record(text: String, at date: Date = Date(), bumpExisting: Bool = true) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let bounded = Self.bounded(text)
        guard !bounded.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }

        if let index = items.firstIndex(where: { $0.text == bounded.text }) {
            guard bumpExisting else { return }
            var existing = items[index]
            existing.copiedAt = date
            existing.truncated = bounded.truncated
            items[index] = existing
            items = ClipboardHistoryOrder.ordered(items)
        } else {
            let pinnedCount = ClipboardHistoryOrder.pinnedCount(items)
            if pinnedCount >= ClipboardHistoryLimits.maxItems {
                ClipboardLog.line("clipboard: history new item not stored reason=pinned-cap count=\(items.count) pinnedCount=\(pinnedCount)")
                return
            }
            let candidate = ClipboardItem(
                id: UUID(),
                text: bounded.text,
                copiedAt: date,
                truncated: bounded.truncated,
                pinned: false,
                pinnedAt: nil
            )
            let next = ClipboardHistoryOrder.capped(items + [candidate])
            guard next.contains(where: { $0.id == candidate.id }) else {
                ClipboardLog.line("clipboard: history new item not stored reason=not-kept count=\(items.count) pinnedCount=\(pinnedCount)")
                return
            }
            items = next
        }
        scheduleSave()
        ClipboardLog.line("clipboard: history updated count=\(items.count) pinnedCount=\(ClipboardHistoryOrder.pinnedCount(items))")
    }

    /// Pins or unpins one saved row. Does not paste and does not drop other rows.
    /// Unpinning leaves the item eligible for a later ordinary eviction.
    func setPinned(_ shouldPin: Bool, id: UUID, at date: Date = Date()) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        guard items[index].pinned != shouldPin else { return }
        var item = items[index]
        item.pinned = shouldPin
        item.pinnedAt = shouldPin ? date : nil
        items[index] = item
        items = ClipboardHistoryOrder.ordered(items)
        scheduleSave()
        let pinnedCount = ClipboardHistoryOrder.pinnedCount(items)
        ClipboardLog.line("clipboard: history pin updated pinned=\(shouldPin) count=\(items.count) pinnedCount=\(pinnedCount)")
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

}

/// In-memory filter of saved plain text. Not a search index, account, or network call.
/// Concealed pasteboard items never reach `ClipboardHistoryStore`, so they cannot match.
///
/// Rule (also in README "Search / 搜索"):
/// - Trim leading and trailing whitespace in the query. Empty after that means no filter.
/// - Otherwise keep items whose full stored string contains the query as a substring.
/// - Comparison is `String.range(of:options:locale:)` with `.caseInsensitive` and
///   locale `en_US_POSIX`, so Latin letters match in either case and the Mac's language
///   does not change the rule. Chinese and other caseless characters match as a substring
///   of the stored text. This is not diacritic-insensitive, width-folding, or fuzzy search.
/// - The 400-character row preview is not the haystack. Paste still uses the stored string.
enum ClipboardHistorySearch {
    static let matchLocale = Locale(identifier: "en_US_POSIX")

    static func normalizedQuery(_ query: String) -> String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func isActive(_ query: String) -> Bool {
        !normalizedQuery(query).isEmpty
    }

    static func matches(storedText: String, query: String) -> Bool {
        let needle = normalizedQuery(query)
        if needle.isEmpty { return true }
        return storedText.range(
            of: needle,
            options: [.caseInsensitive],
            locale: matchLocale
        ) != nil
    }

    /// Preserves store order: pinned items first, then unpinned items newest first.
    /// Does not read the history file or log any text. Hiding a row does not change pin state.
    static func filtered(_ items: [ClipboardItem], query: String) -> [ClipboardItem] {
        guard isActive(query) else { return items }
        return items.filter { matches(storedText: $0.text, query: query) }
    }

    /// Keep the current row when it is still visible. Otherwise select the first visible row.
    static func alignedSelection(current: UUID?, in items: [ClipboardItem]) -> UUID? {
        if let current, items.contains(where: { $0.id == current }) {
            return current
        }
        return items.first?.id
    }
}
