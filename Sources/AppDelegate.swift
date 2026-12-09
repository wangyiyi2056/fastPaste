import AppKit
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let store: ClipboardStore
    private let shortcuts: ShortcutPreferences
    private let directPaste: DirectPaste
    private var statusItem: NSStatusItem?
    private var shortcutHintObserver: AnyCancellable?
    private var panel: HistoryPanel?
    private var pasteTarget: PasteTarget?

    init(store: ClipboardStore, shortcuts: ShortcutPreferences? = nil, directPaste: DirectPaste? = nil) {
        self.store = store
        self.shortcuts = shortcuts ?? ShortcutPreferences()
        self.directPaste = directPaste ?? DirectPaste()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        installEditMenu()

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem = item
        if let button = item.button {
            button.image = NSImage(
                systemSymbolName: "clipboard",
                accessibilityDescription: "fastPaste"
            )
            button.image?.isTemplate = true
            button.identifier = NSUserInterfaceItemIdentifier("FastPasteStatus")
            button.setAccessibilityLabel("fastPaste 剪贴板历史")
            button.target = self
            button.action = #selector(toggleHistory)
            button.sendAction(on: .leftMouseDown)
        }
        shortcutHintObserver = shortcuts.$statusItemHint.sink { [weak button = item.button] hint in
            button?.toolTip = hint.map { "fastPaste · 剪贴板历史（\($0)）" } ?? "fastPaste · 剪贴板历史"
        }
        shortcuts.start { [weak self] in self?.toggleHistory() }

        store.start()
        DispatchQueue.main.async { [weak self] in self?.showHistory(rememberingPasteTarget: false) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showHistory(rememberingPasteTarget: false)
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        store.stop()
        shortcuts.stop()
        directPaste.cancelPending()
        shortcutHintObserver = nil
        if let statusItem {
            NSStatusBar.system.removeStatusItem(statusItem)
        }
    }

    @objc func toggleHistory() {
        if let panel, panel.isVisible {
            hideHistory()
        } else {
            showHistory()
        }
    }

    func showHistory(rememberingPasteTarget: Bool = true) {
        if let panel, panel.isVisible, panel.isKeyWindow { return }

        directPaste.cancelPending()
        if rememberingPasteTarget {
            pasteTarget = directPaste.captureTarget()
        } else {
            directPaste.refreshPermission()
            pasteTarget = nil
        }
        store.scan()
        let window = panel ?? HistoryPanel()
        panel = window
        window.delegate = self
        showHistoryContent(in: window)
        position(window)

        window.orderFrontRegardless()
        window.makeKey()
        DispatchQueue.main.async { [weak window] in
            guard let window, window.isVisible, !window.isKeyWindow else { return }
            window.makeKey()
        }
    }

    private func showHistoryContent(in window: HistoryPanel) {
        window.contentView = NSHostingView(rootView: HistoryView(
            store: store,
            directPaste: directPaste,
            onRestore: { [weak self] entry in self?.restore(entry, andPaste: true) },
            onCopy: { [weak self] entry in self?.restore(entry, andPaste: false) },
            onClose: { [weak self] in self?.hideHistory() },
            onQuit: { NSApp.terminate(nil) },
            onOpenSettings: { [weak self] in self?.showSettings() },
            hasPasteTarget: pasteTarget != nil
        ))
    }

    private func showSettings() {
        guard let window = panel, window.isVisible else { return }
        window.contentView = NSHostingView(rootView: ShortcutSettingsView(
            preferences: shortcuts,
            directPaste: directPaste,
            onDone: { [weak self, weak window] in
                guard let self, let window else { return }
                self.shortcuts.cancelRecording()
                self.showHistoryContent(in: window)
            }
        ))
    }

    private func hideHistory() {
        shortcuts.cancelRecording()
        directPaste.cancelPending()
        pasteTarget = nil
        panel?.orderOut(nil)
        panel?.contentView = nil
    }

    func windowDidResignKey(_ notification: Notification) {
        guard let window = notification.object as? HistoryPanel else { return }
        DispatchQueue.main.async { [weak self, weak window] in
            guard let window, window.isVisible, !window.isKeyWindow,
                  window.attachedSheet == nil, NSApp.modalWindow == nil else { return }
            self?.hideHistory()
        }
    }

    private func restore(_ entry: ClipboardEntry, andPaste: Bool) {
        if let write = store.restore(entry) {
            let target = andPaste ? pasteTarget : nil
            hideHistory()
            if let target {
                directPaste.paste(to: target, whileClipboardIsCurrent: { [weak store] in
                    store?.clipboardIsCurrent(write) == true
                })
            }
        } else if let panel {
            let alert = NSAlert()
            alert.messageText = "无法写入剪贴板"
            alert.informativeText = "请再选一次要复用的记录。"
            alert.addButton(withTitle: "好")
            alert.beginSheetModal(for: panel)
        }
    }

    private func position(_ window: HistoryPanel) {
        let buttonFrame: NSRect? = statusItem?.button.flatMap { button in
            guard let statusWindow = button.window, statusWindow.isVisible else { return nil }
            return statusWindow.convertToScreen(button.convert(button.bounds, to: nil))
        }
        let anchorScreen = buttonFrame.flatMap { frame in
            NSScreen.screens.first { $0.frame.intersects(frame) && frame.midY > $0.visibleFrame.maxY }
        }
        guard let screen = anchorScreen
            ?? NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
            ?? NSScreen.main else {
            window.center()
            return
        }
        let bounds = screen.visibleFrame
        let width = window.frame.width
        let anchor = anchorScreen == nil ? bounds.midX : (buttonFrame?.midX ?? bounds.midX)
        let maxX = max(bounds.minX + 8, bounds.maxX - width - 8)
        let x = min(max(anchor - width / 2, bounds.minX + 8), maxX)
        window.setFrameTopLeftPoint(NSPoint(x: x, y: bounds.maxY - 6))
    }

    private func installEditMenu() {
        let mainMenu = NSMenu()
        let edit = NSMenu(title: "编辑")
        let editItem = NSMenuItem()
        editItem.submenu = edit
        mainMenu.addItem(editItem)

        edit.addItem(withTitle: "撤销", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "重做", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "复制", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        NSApp.mainMenu = mainMenu
    }
}

@MainActor
private final class HistoryPanel: NSPanel {
    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 464, height: 520),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        title = "fastPaste"
        identifier = NSUserInterfaceItemIdentifier("FastPasteHistory")
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isFloatingPanel = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        level = .floating
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient]
        animationBehavior = .utilityWindow
    }

    override var canBecomeKey: Bool { true }
}
