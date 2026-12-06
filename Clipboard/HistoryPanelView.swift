import AppKit
import SwiftUI

final class HistorySession: ObservableObject {
    @Published var selectedID: UUID?
    /// Raw filter-field text. Not persisted and never logged. See `ClipboardHistorySearch`.
    @Published var searchText = ""
    /// Bumped each time the panel is shown so the filter field can become first responder.
    @Published var focusSearchToken = 0
    @Published var accessibilityTrusted = false
    @Published var pasteBlocked = false
    @Published var noPreviousApp = false
    @Published var activationFailed = false
    @Published var keyEventFailed = false
    @Published var pasteboardWriteFailed = false
    @Published var settingsOpenFailed = false
    @Published var hotKeyFailureStatus: Int?
    @Published var confirmingClear = false
}

/// History panel. The list is an in-memory filter of `store.items`.
/// Store order is pinned items first (most recently pinned first), then unpinned items newest first.
/// An empty query shows the full capped history. The pin control is a separate button and does not paste.
/// Keyboard handling for Return, Esc, and the arrow keys lives in `AppDelegate`.
struct HistoryPanelView: View {
    @ObservedObject var store: ClipboardHistoryStore
    @ObservedObject var session: HistorySession
    var onPaste: (ClipboardItem) -> Void
    var onClear: () -> Void
    var onQuit: () -> Void
    var onRequestPermission: () -> Void
    var onOpenSettings: () -> Void

    @State private var hoveredID: UUID?
    @FocusState private var searchFieldFocused: Bool

    private var visibleItems: [ClipboardItem] {
        ClipboardHistorySearch.filtered(store.items, query: session.searchText)
    }

    private var itemIDs: [UUID] {
        store.items.map { $0.id }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            hint
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 12)

            Divider()

            searchField
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 10)

            list
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()

            footer
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, session.accessibilityTrusted && session.hotKeyFailureStatus == nil ? 14 : 8)

            if session.hotKeyFailureStatus != nil {
                hotKeyBanner
                    .padding(.horizontal, 12)
                    .padding(.bottom, session.accessibilityTrusted ? 12 : 0)
            }

            if showsNotice {
                noticeBanner
                    .padding(12)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("clipboard.history")
        .defaultFocus($searchFieldFocused, true)
        .onAppear(perform: alignSelection)
        .onChange(of: itemIDs) { _, _ in
            alignSelection()
        }
        .onChange(of: session.searchText) { _, _ in
            alignSelection()
        }
        .onChange(of: session.focusSearchToken) { _, _ in
            searchFieldFocused = true
            DispatchQueue.main.async {
                searchFieldFocused = true
            }
        }
    }

    private var hint: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Type to filter saved text. Click a row to paste into the previous app.")
                .font(.subheadline)
            Text("输入关键字过滤已保存的文字。点击一行即可粘贴到上一个应用。")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("⌃⌥V opens this panel · ↑↓ move · Return pastes · Esc closes")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("Pinned items stay above the others. The pin control does not paste.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("已钉住的条目排在其余条目上面。钉住控件不会粘贴。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var searchField: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Filter · 过滤")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField("Filter saved text · 过滤", text: $session.searchText)
                    .textFieldStyle(.plain)
                    .lineLimit(1)
                    .focused($searchFieldFocused)
                    .autocorrectionDisabled(true)
                    .accessibilityLabel("Filter history")
                    .accessibilityHint("Show saved items whose text contains this keyword. Clear the field to show every saved item.")
                    .accessibilityIdentifier("clipboard.history.search")
                if !session.searchText.isEmpty {
                    Button {
                        session.searchText = ""
                        searchFieldFocused = true
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear filter")
                    .accessibilityIdentifier("clipboard.history.search.clear")
                    .help("Clear filter")
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
            )
        }
    }

    private var list: some View {
        Group {
            if store.items.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Nothing copied yet")
                        .font(.headline)
                    Text("Copy text in another app and it will be listed here.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("在其他应用里复制文字后，会显示在这里。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .accessibilityIdentifier("clipboard.history.empty")
            } else if visibleItems.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("No matches")
                        .font(.headline)
                    Text("No saved text contains this filter. Clear the field to show the full history.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("没有包含该关键字的已保存文字。清空输入框可显示全部历史。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .accessibilityIdentifier("clipboard.history.noMatches")
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 4) {
                            ForEach(visibleItems) { item in
                                row(item)
                                    .id(item.id)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                    }
                    .onAppear {
                        guard let id = session.selectedID else { return }
                        proxy.scrollTo(id, anchor: .center)
                    }
                    .onChange(of: session.selectedID) { _, id in
                        guard let id else { return }
                        proxy.scrollTo(id, anchor: .center)
                    }
                }
            }
        }
    }

    private func row(_ item: ClipboardItem) -> some View {
        let selected = session.selectedID == item.id
        let hovered = hoveredID == item.id
        return HStack(alignment: .center, spacing: 6) {
            Button {
                session.selectedID = item.id
                onPaste(item)
            } label: {
                HStack(alignment: .top, spacing: 8) {
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(selected ? Color.accentColor : Color.clear)
                        .frame(width: 3)
                        .padding(.vertical, 4)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(rowPreview(item.text))
                            .font(.body)
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        HStack(spacing: 8) {
                            Text(item.copiedAt, style: .relative)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if item.pinned {
                                Text("Pinned · 已钉住")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            if item.truncated {
                                Text("Shortened · 已截短")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                    .padding(.vertical, 8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: .leading)
            .focusEffectDisabled()
            .accessibilityLabel(Text(String(item.text.prefix(200))))
            .accessibilityHint(Text("Paste into the previous app"))
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("clipboard.history.row")
            .help("Paste into the previous app")

            pinControl(item)
        }
        .padding(.trailing, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(rowFill(selected: selected, hovered: hovered))
        )
        .onHover { hovering in
            hoveredID = hovering ? item.id : (hoveredID == item.id ? nil : hoveredID)
        }
    }

    /// Separate from the paste button. Activating it only changes pin state.
    private func pinControl(_ item: ClipboardItem) -> some View {
        let title = item.pinned ? "Unpin" : "Pin"
        let help = item.pinned ? "Unpin · 取消钉住" : "Pin · 钉住"
        return Button {
            store.setPinned(!item.pinned, id: item.id)
        } label: {
            Label(title, systemImage: item.pinned ? "pin.fill" : "pin")
                .font(.caption)
                .foregroundStyle(item.pinned ? Color.accentColor : Color.secondary)
                .lineLimit(1)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(item.pinned ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.06))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: true, vertical: true)
        .layoutPriority(1)
        .accessibilityLabel(Text(item.pinned ? "Unpin, 取消钉住" : "Pin, 钉住"))
        .accessibilityHint(Text(item.pinned
            ? "Unpin this saved item. This does not paste. It can later be removed when history is full."
            : "Pin this saved item. This does not paste. Pinned items stay above unpinned items and are not removed when history is full."))
        .accessibilityIdentifier("clipboard.history.pin")
        .help(help)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 10) {
            if session.confirmingClear {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Clear history on this Mac?")
                        .font(.subheadline.weight(.semibold))
                    Text("Deletes the saved list, including pinned items. Does not clear the system pasteboard.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("会删除已保存的列表（含已钉住的条目），不会清空系统剪贴板。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack(spacing: 8) {
                        Button("Clear history", role: .destructive) {
                            session.confirmingClear = false
                            onClear()
                        }
                        .controlSize(.small)
                        Button("Cancel") {
                            session.confirmingClear = false
                        }
                        .controlSize(.small)
                    }
                }
            } else {
                HStack(alignment: .center, spacing: 12) {
                    Text(countLabel)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    Spacer(minLength: 8)
                    Button("Clear") {
                        session.confirmingClear = true
                    }
                    .controlSize(.small)
                    .disabled(store.items.isEmpty)
                    Button("Quit") {
                        onQuit()
                    }
                    .controlSize(.small)
                }
            }
        }
    }

    private var hotKeyBanner: some View {
        let status = session.hotKeyFailureStatus ?? 0
        return VStack(alignment: .leading, spacing: 4) {
            Text("Control-Option-V is unavailable (status \(status)). Use the menu bar icon.")
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
            Text("全局快捷键不可用，请使用菜单栏图标。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.06))
        )
        .accessibilityIdentifier("clipboard.history.hotkey")
    }

    private var noticeBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !session.accessibilityTrusted {
                Text("Accessibility is required to paste")
                    .font(.subheadline.weight(.semibold))
                Text("需要辅助功能权限才能自动粘贴。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("System Settings → Privacy & Security → Accessibility → turn on Clipboard for the app you launched.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("That permission lets Clipboard send Command-V. Input Monitoring is not requested. After a rebuild, remove the old entry, add the new Clipboard.app, then quit and reopen.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if session.pasteboardWriteFailed {
                Text("Could not put this item on the system pasteboard.")
                    .font(.caption)
                    .fixedSize(horizontal: false, vertical: true)
                Text("无法写入系统剪贴板。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if session.pasteBlocked {
                Text("Not pasted. This item is on the system pasteboard. Close this panel and press ⌘V in the other app, or grant Accessibility and select it again.")
                    .font(.caption)
                    .fixedSize(horizontal: false, vertical: true)
                Text("没有自动粘贴。内容已放回系统剪贴板。关闭此面板后，在目标应用按 ⌘V。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if session.noPreviousApp {
                Text("No previous app is recorded yet. The text is on the system pasteboard.")
                    .font(.caption)
                    .fixedSize(horizontal: false, vertical: true)
                Text("尚未记录上一个应用。文字已在系统剪贴板上。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if session.activationFailed {
                Text("Could not switch to the previous app. The text is on the system pasteboard; press ⌘V there.")
                    .font(.caption)
                    .fixedSize(horizontal: false, vertical: true)
                Text("无法切回上一个应用。文字已在系统剪贴板上，请在那里按 ⌘V。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if session.keyEventFailed {
                Text("Could not create the Command-V event. The text is on the system pasteboard.")
                    .font(.caption)
                    .fixedSize(horizontal: false, vertical: true)
                Text("无法发送 Command-V。文字已在系统剪贴板上。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if session.settingsOpenFailed {
                Text("Could not open System Settings. Open Privacy & Security → Accessibility yourself.")
                    .font(.caption)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !session.accessibilityTrusted {
                HStack(spacing: 8) {
                    Button("Request Permission") {
                        onRequestPermission()
                    }
                    .controlSize(.small)
                    Button("Open Settings") {
                        onOpenSettings()
                    }
                    .controlSize(.small)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.orange.opacity(0.14))
        )
        .accessibilityIdentifier("clipboard.history.permission")
    }

    private var showsNotice: Bool {
        !session.accessibilityTrusted
            || session.pasteBlocked
            || session.pasteboardWriteFailed
            || session.noPreviousApp
            || session.activationFailed
            || session.keyEventFailed
    }

    /// Display-only prefix. Paste still uses the stored string, which may be longer.
    private func rowPreview(_ text: String) -> String {
        let limit = 400
        guard text.count > limit else { return text }
        return String(text.prefix(limit))
    }

    private func rowFill(selected: Bool, hovered: Bool) -> Color {
        if selected {
            return Color.accentColor.opacity(0.16)
        }
        if hovered {
            return Color.primary.opacity(0.05)
        }
        return Color.clear
    }

    private var countLabel: String {
        let cap = ClipboardHistoryLimits.maxItems
        let pinned = store.items.reduce(0) { $0 + ($1.pinned ? 1 : 0) }
        let pinnedSuffix = pinned > 0 ? " · \(pinned) pinned" : ""
        if ClipboardHistorySearch.isActive(session.searchText) {
            return "\(visibleItems.count) matching · \(store.items.count) / \(cap)\(pinnedSuffix)"
        }
        return "\(store.items.count) / \(cap)\(pinnedSuffix)"
    }

    private func alignSelection() {
        let aligned = ClipboardHistorySearch.alignedSelection(current: session.selectedID, in: visibleItems)
        if session.selectedID != aligned {
            session.selectedID = aligned
        }
    }
}
