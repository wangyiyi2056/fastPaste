import AppKit
import Carbon.HIToolbox
import SwiftUI

// Select the property wrapper when building with standalone Command Line Tools.
private typealias ViewState<Value> = SwiftUI.State<Value>

struct HistoryView: View {
    private static let appIcon = Bundle.main.url(forResource: "AppIcon", withExtension: "icns")
        .flatMap { NSImage(contentsOf: $0) }

    @ObservedObject var store: ClipboardStore
    @ObservedObject var directPaste: DirectPaste
    let onRestore: (ClipboardEntry) -> Void
    let onCopy: (ClipboardEntry) -> Void
    let onClose: () -> Void
    let onQuit: () -> Void
    let onOpenSettings: () -> Void
    var hasPasteTarget = true

    private enum HistoryFilter: Hashable {
        case all
        case pinned
    }

    @ViewState private var filter = HistoryFilter.all
    @ViewState private var query = ""
    @ViewState private var selectedID: UUID?
    @ViewState private var previewID: UUID?
    @ViewState private var showPinLimit = false
    @ViewState private var confirmClear = false
    @FocusState private var searchFocused: Bool

    private var pasteReady: Bool { directPaste.isEnabled && directPaste.isTrusted && hasPasteTarget }

    private var visibleEntries: [ClipboardEntry] {
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matching = store.entries.filter {
            search.isEmpty || $0.text.localizedStandardContains(search)
        }
        let pinned = matching.filter(\.isPinned)
        return filter == .pinned ? pinned : pinned + matching.filter { !$0.isPinned }
    }

    var body: some View {
        let entries = visibleEntries
        let selection = entries.first(where: { $0.id == selectedID }) ?? entries.first
        let preview = store.entries.first { $0.id == previewID }

        Group {
            if let preview {
                previewContent(preview)
            } else {
                historyContent(entries, selection: selection)
            }
        }
        .frame(width: 464, height: 520)
        .background(Color(nsColor: .windowBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(Color.primary.opacity(0.13), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .background(HistoryKeyMonitor { handleKey($0, entries: entries, selection: selection, preview: preview) })
        .alert("清除未置顶的历史？", isPresented: $confirmClear) {
            Button("取消", role: .cancel) {}
            Button("清除", role: .destructive) { store.clear(keepingPinned: true) }
        } message: {
            Text("置顶记录会保留。")
        }
        .onAppear {
            DispatchQueue.main.async { searchFocused = true }
        }
        .onChange(of: query) { _ in selectedID = nil }
        .onChange(of: filter) { _ in selectedID = nil }
        .onChange(of: store.entries.lazy.filter(\.isPinned).count) { _ in showPinLimit = false }
        .onChange(of: entries.map(\.id)) { ids in
            if let selectedID, !ids.contains(selectedID) {
                self.selectedID = nil
            }
        }
        .onChange(of: preview?.id) { id in
            if id == nil {
                DispatchQueue.main.async { searchFocused = true }
            } else {
                searchFocused = false
            }
        }
    }

    private func historyContent(_ entries: [ClipboardEntry], selection: ClipboardEntry?) -> some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 20)
                .padding(.top, 19)
                .padding(.bottom, 16)

            searchField
                .padding(.horizontal, 20)
                .padding(.bottom, 11)

            if store.accessDenied || store.storageError != nil || showPinLimit {
                notices
                    .padding(.horizontal, 20)
                    .padding(.bottom, 9)
            }

            if directPaste.isEnabled && !directPaste.isTrusted {
                pastePermissionRow
                    .padding(.horizontal, 20)
                    .padding(.bottom, 9)
            }

            filterBar(count: entries.count, selection: selection)
                .padding(.horizontal, 20)
                .padding(.bottom, 8)

            if entries.isEmpty {
                emptyState
            } else {
                entryList(entries, selected: selection?.id)
            }

            Divider()
            footer
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
        }
    }

    private var notices: some View {
        VStack(alignment: .leading, spacing: 6) {
            if store.accessDenied {
                Label("请在「系统设置 → 隐私与安全性 → 从其他 App 粘贴」中允许 fastPaste 访问剪贴板。",
                      systemImage: "lock")
            }
            if let storageError = store.storageError {
                Label(storageError, systemImage: "exclamationmark.triangle")
            }
            if showPinLimit {
                Label("最多置顶 20 条记录。取消一条置顶后可再添加。", systemImage: "pin")
            }
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(Color.orange.opacity(0.11), in: RoundedRectangle(cornerRadius: 7))
    }

    private var pastePermissionRow: some View {
        HStack(spacing: 8) {
            Label("粘贴到原位置需要辅助功能权限", systemImage: "cursorarrow.click")
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Button("启用直接粘贴", action: onOpenSettings)
                .buttonStyle(.borderless)
                .foregroundStyle(Color.accentColor)
                .accessibilityIdentifier("FastPasteEnableDirectPaste")
        }
        .font(.system(size: 11))
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(Color.accentColor.opacity(0.09), in: RoundedRectangle(cornerRadius: 7))
    }

    private var header: some View {
        HStack(spacing: 11) {
            Group {
                if let icon = Self.appIcon {
                    Image(nsImage: icon)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: 37, height: 37)
                } else {
                    Image(systemName: "list.clipboard")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 37, height: 37)
                        .background(Color.accentColor.opacity(0.13), in: RoundedRectangle(cornerRadius: 10))
                }
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("fastPaste")
                    .font(.system(size: 19, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Text("剪贴板")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if store.isPaused {
                Label("已暂停", systemImage: "pause.circle.fill")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            Button(action: onOpenSettings) {
                Label("设置", systemImage: "gearshape")
                    .font(.system(size: 11, weight: .medium))
            }
            .buttonStyle(.bordered)
            .help("快捷键与直接粘贴")
            .accessibilityIdentifier("FastPasteOpenSettings")

            Menu {
                Button(store.isPaused ? "继续记录" : "暂停记录") {
                    store.setPaused(!store.isPaused)
                }
                Button("清除未置顶历史…", role: .destructive) { confirmClear = true }
                    .disabled(store.entries.allSatisfy(\.isPinned) && store.storageError == nil)
                Divider()
                Button("退出 fastPaste", action: onQuit)
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 19))
                    .foregroundStyle(.secondary)
                    .frame(width: 29, height: 29)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("剪贴板选项")
            .help("剪贴板选项")
        }
    }

    private func filterBar(count: Int, selection: ClipboardEntry?) -> some View {
        HStack(spacing: 10) {
            Picker("历史筛选", selection: $filter) {
                Text("全部").tag(HistoryFilter.all)
                Text("置顶").tag(HistoryFilter.pinned)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .controlSize(.small)
            .frame(width: 116)
            .accessibilityLabel("历史筛选")

            Spacer()
            Text("\(count) 条")
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(.secondary)

            if let selection {
                Button {
                    togglePin(selection)
                } label: {
                    Image(systemName: selection.isPinned ? "pin.slash" : "pin")
                        .font(.system(size: 12, weight: .medium))
                        .frame(width: 25, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(pinActionTitle(selection))
                .help(pinActionTitle(selection))
            }
        }
    }

    private func pinActionTitle(_ entry: ClipboardEntry) -> String {
        entry.isPinned ? "取消置顶" : "置顶记录"
    }

    private func togglePin(_ entry: ClipboardEntry) {
        let updated = store.togglePin(entry)
        showPinLimit = !updated && !entry.isPinned
            && store.entries.lazy.filter(\.isPinned).count >= ClipboardStore.pinLimit
        if updated {
            selectedID = entry.id
        }
        searchFocused = true
    }

    private var searchField: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            TextField("搜索文本和链接", text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused($searchFocused)
                .accessibilityLabel("搜索文本和链接")

            if !query.isEmpty {
                Button {
                    query = ""
                    searchFocused = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清除搜索")
                .help("清除搜索")
            }
        }
        .frame(height: 37)
        .padding(.horizontal, 10)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 9))
        .overlay {
            RoundedRectangle(cornerRadius: 9)
                .strokeBorder(searchFocused ? Color.accentColor.opacity(0.64) : Color.primary.opacity(0.13))
                .allowsHitTesting(false)
        }
    }

    private var emptyState: some View {
        let searching = !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        return VStack(spacing: 8) {
            Image(systemName: searching ? "magnifyingglass" : (filter == .pinned ? "pin" : "doc.on.clipboard"))
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(.secondary)
                .padding(.bottom, 3)
                .accessibilityHidden(true)
            Text(searching ? "没有匹配的记录" : (filter == .pinned ? "还没有置顶记录" : "剪贴板历史为空"))
                .font(.system(size: 14, weight: .semibold))
            if searching || !store.accessDenied {
                Text(searching ? "试试其他关键词" : emptyInstruction)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyInstruction: String {
        if filter == .pinned {
            return "在「全部」中选中常用记录，再点置顶"
        }
        return store.isPaused ? "继续记录后，新复制的内容会显示在这里" : "在任意应用中按 ⌘C 复制文本或链接"
    }

    private func entryList(_ entries: [ClipboardEntry], selected: UUID?) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 5) {
                    ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                        Button {
                            onRestore(entry)
                        } label: {
                            HistoryRow(entry: entry, isSelected: entry.id == selected,
                                       quickPick: index < 9 ? index + 1 : nil)
                        }
                        .buttonStyle(.plain)
                        .id(entry.id)
                        .contextMenu {
                            if pasteReady {
                                Button("粘贴到原位置") { onRestore(entry) }
                            }
                            Button("复制到剪贴板") { onCopy(entry) }
                            Button("预览全文") { previewID = entry.id }
                            Button(pinActionTitle(entry)) { togglePin(entry) }
                            Divider()
                            Button("删除记录", role: .destructive) { store.remove(entry) }
                        }
                        .accessibilityAddTraits(entry.id == selected ? .isSelected : [])
                        .accessibilityHint(pasteReady ? "粘贴到原位置" : "复制到剪贴板")
                        .accessibilityAction(named: "复制到剪贴板") { onCopy(entry) }
                        .accessibilityAction(named: "预览全文") { previewID = entry.id }
                        .accessibilityAction(named: Text(pinActionTitle(entry))) { togglePin(entry) }
                        .accessibilityAction(named: "删除记录") { store.remove(entry) }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 8)
            }
            .onChange(of: selected) { id in
                if let id { proxy.scrollTo(id) }
            }
            .onChange(of: entries.firstIndex { $0.id == selected }) { _ in
                if let selected { proxy.scrollTo(selected) }
            }
        }
    }

    private func previewContent(_ entry: ClipboardEntry) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button {
                    previewID = nil
                } label: {
                    Label("历史", systemImage: "chevron.left")
                }
                .buttonStyle(.borderless)
                .help("返回历史")

                Spacer()
                Text(entry.kind == .link ? "链接预览" : "文本预览")
                    .font(.system(size: 15, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()

                if entry.isPinned {
                    Image(systemName: "pin.fill")
                        .foregroundStyle(Color.accentColor)
                        .accessibilityLabel("已置顶")
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 17)

            ScrollView {
                Text(verbatim: entry.text)
                    .font(.system(size: 13))
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(14)
            }
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 9))
            .clipShape(RoundedRectangle(cornerRadius: 9))
            .padding(.horizontal, 20)
            .padding(.bottom, 15)

            Divider()
            HStack {
                keyboardHint("Esc", "返回")
                    .foregroundStyle(.secondary)
                Spacer()
                if pasteReady {
                    Button("仅复制") { onCopy(entry) }
                        .buttonStyle(.bordered)
                }
                Button {
                    onRestore(entry)
                } label: {
                    Label(pasteReady ? "粘贴到原位置" : "复制到剪贴板",
                          systemImage: pasteReady ? "cursorarrow.click" : "clipboard")
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            keyboardHint("↑ ↓", "选择")
            keyboardHint("↵", pasteReady ? "粘贴" : "复制")
            keyboardHint("⌘1–9", pasteReady ? "快速粘贴" : "快速复制")
            keyboardHint("⌘↵", "预览")
            Spacer(minLength: 0)
            if pasteReady {
                keyboardHint("⌥↵", "仅复制")
            } else {
                keyboardHint("⌘V", "手动粘贴")
            }
        }
        .foregroundStyle(.secondary)
        .frame(height: 19)
    }

    private func keyboardHint(_ keys: String, _ action: String) -> some View {
        HStack(spacing: 5) {
            Text(keys)
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Color.primary.opacity(0.075), in: RoundedRectangle(cornerRadius: 4))
            Text(action)
                .font(.system(size: 11))
        }
        .accessibilityElement(children: .combine)
    }

    private func handleKey(
        _ event: NSEvent,
        entries: [ClipboardEntry],
        selection: ClipboardEntry?,
        preview: ClipboardEntry?
    ) -> Bool {
        let modifiers = event.modifierFlags.intersection([.shift, .control, .option, .command])
        let key = Int(event.keyCode)
        let isReturn = key == kVK_Return || key == kVK_ANSI_KeypadEnter
        if modifiers == .option, isReturn, let entry = preview ?? selection {
            onCopy(entry)
            return true
        }
        if modifiers == .command {
            if isReturn, let selection {
                previewID = preview == nil ? selection.id : nil
                return true
            }
            guard preview == nil, let index = quickPickIndex(for: event),
                  entries.indices.contains(index) else { return false }
            onRestore(entries[index])
            return true
        }
        guard modifiers.isEmpty else { return false }

        switch key {
        case kVK_Escape:
            if preview == nil {
                onClose()
            } else {
                previewID = nil
            }
        case kVK_DownArrow, kVK_UpArrow:
            guard preview == nil, let selection,
                  let selectedIndex = entries.firstIndex(where: { $0.id == selection.id }) else { return false }
            let direction = key == kVK_DownArrow ? 1 : -1
            let nextIndex = min(max(selectedIndex + direction, 0), entries.count - 1)
            selectedID = entries[nextIndex].id
        case kVK_Return, kVK_ANSI_KeypadEnter:
            guard let entry = preview ?? selection else { return false }
            onRestore(entry)
        default:
            return false
        }
        return true
    }

    private func quickPickIndex(for event: NSEvent) -> Int? {
        if let number = event.charactersIgnoringModifiers.flatMap(Int.init), (1...9).contains(number) {
            return number - 1
        }
        let digitKeys = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5,
                         kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9]
        return digitKeys.firstIndex(of: Int(event.keyCode))
    }
}

private struct HistoryRow: View {
    let entry: ClipboardEntry
    let isSelected: Bool
    let quickPick: Int?
    @ViewState private var isHovered = false

    var body: some View {
        let isLink = entry.kind == .link

        HStack(spacing: 10) {
            Image(systemName: isLink ? "link" : "text.alignleft")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(isLink ? Color.accentColor : Color.secondary)
                .frame(width: 28, height: 28)
                .background(
                    isLink ? Color.accentColor.opacity(0.13) : Color.primary.opacity(0.065),
                    in: RoundedRectangle(cornerRadius: 7)
                )
                .accessibilityLabel(isLink ? "链接" : "文本")

            Text(verbatim: String(entry.text.prefix(260)))
                .font(.system(size: 13))
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            if entry.isPinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.accentColor)
                    .accessibilityLabel("已置顶")
            }

            Group {
                if Calendar.current.isDateInToday(entry.copiedAt) {
                    Text(entry.copiedAt, style: .time)
                } else {
                    Text(entry.copiedAt, format: .dateTime.month().day())
                }
            }
            .font(.system(size: 10).monospacedDigit())
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .fixedSize()

            if let quickPick {
                Text("⌘\(quickPick)")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 4))
                    .accessibilityLabel("快捷键 Command 加 \(quickPick)")
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 6)
        .frame(minHeight: 45)
        .background {
            RoundedRectangle(cornerRadius: 9)
                .fill(isSelected ? Color.accentColor.opacity(0.12) : Color.primary.opacity(isHovered ? 0.075 : 0.035))
        }
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: 9)
                    .strokeBorder(Color.accentColor.opacity(0.45))
                    .allowsHitTesting(false)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 9))
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .combine)
    }
}

private struct HistoryKeyMonitor: NSViewRepresentable {
    let keyDown: (NSEvent) -> Bool

    func makeNSView(context: Context) -> MonitorView { MonitorView() }

    func updateNSView(_ view: MonitorView, context: Context) {
        view.keyDown = keyDown
    }

    final class MonitorView: NSView {
        var keyDown: ((NSEvent) -> Bool)?
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
            guard window != nil else { return }

            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, let window = self.window, event.window === window,
                      window.attachedSheet == nil else { return event }
                if let fieldEditor = window.firstResponder as? NSTextView, fieldEditor.hasMarkedText() {
                    return event
                }
                return self.keyDown?(event) == true ? nil : event
            }
        }

        deinit {
            if let monitor { NSEvent.removeMonitor(monitor) }
        }
    }
}
