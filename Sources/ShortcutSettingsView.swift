import AppKit
import Carbon.HIToolbox
import SwiftUI

struct ShortcutSettingsView: View {
    @ObservedObject var preferences: ShortcutPreferences
    @ObservedObject var directPaste: DirectPaste
    let onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, 20)
                .padding(.bottom, 15)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    directPasteSettings
                    shortcutSettings
                    panelShortcuts
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
            }
        }
        .padding(.top, 19)
        .frame(width: 464, height: 520)
        .background(Color(nsColor: .windowBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(Color.primary.opacity(0.13), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .background(ShortcutCaptureView(handleEvent: handleKeyDown))
        .onAppear { directPaste.refreshPermission() }
        .onDisappear { preferences.cancelRecording() }
    }

    private var directPasteSettings: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("直接粘贴")
                    .font(.system(size: 13, weight: .semibold))
                    .accessibilityHidden(true)
                Spacer()
                Toggle(
                    "直接粘贴",
                    isOn: Binding(get: { directPaste.isEnabled }, set: directPaste.setEnabled)
                )
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .accessibilityIdentifier("FastPasteDirectPasteToggle")
            }

            Text(directPaste.isEnabled
                 ? "选中历史后粘贴到原来的光标位置。必要时可按 ⌘V。"
                 : "选中历史后复制到剪贴板，再按 ⌘V 粘贴。")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            if directPaste.isEnabled {
                HStack(spacing: 8) {
                    Label(
                        directPaste.isTrusted ? "辅助功能权限已开启" : "需要辅助功能权限",
                        systemImage: directPaste.isTrusted ? "checkmark.circle" : "lock"
                    )
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    if !directPaste.isTrusted {
                        Button("设置辅助功能", action: directPaste.requestPermission)
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .accessibilityIdentifier("FastPasteRequestPastePermission")
                    }
                }
            }
        }
        .padding(14)
        .background { cardBackground() }
    }

    private var shortcutSettings: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("打开或收起历史面板")
                        .font(.system(size: 13, weight: .semibold))
                    Text("在其他应用中也能使用。")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                keycap(preferences.selected.displayName, emphasized: true)
                    .accessibilityLabel("当前快捷键 \(preferences.selected.displayName)")
            }

            HStack(spacing: 10) {
                Button(preferences.isRecording ? "取消录入" : "录入新快捷键") {
                    if preferences.isRecording {
                        preferences.cancelRecording()
                    } else {
                        preferences.beginRecording()
                    }
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("FastPasteRecordShortcut")

                Button("恢复默认") { preferences.reset() }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("FastPasteResetShortcut")
                Spacer(minLength: 0)
            }

            if let message = preferences.message {
                Label(message, systemImage: "exclamationmark.circle")
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            } else if preferences.isRecording {
                Label("按下组合键开始录入。若没有反应，请试试其他组合。按 Esc 取消。", systemImage: "keyboard")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .background { cardBackground(emphasized: preferences.isRecording) }
    }

    private var panelShortcuts: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("面板内快捷键")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)

            VStack(spacing: 0) {
                keyboardGuide("移动选择", keys: "↑ / ↓")
                Divider()
                keyboardGuide("粘贴或复制选中项", keys: "↵")
                Divider()
                keyboardGuide("仅复制到剪贴板", keys: "⌥↵")
                Divider()
                keyboardGuide("预览选中项", keys: "⌘↵")
                Divider()
                keyboardGuide("快速选择当前列表的前 9 项", keys: "⌘1 … ⌘9")
                Divider()
                keyboardGuide("关闭面板", keys: "Esc")
            }
            .padding(.horizontal, 12)
            .background { cardBackground() }
        }
    }

    private func cardBackground(emphasized: Bool = false) -> some View {
        RoundedRectangle(cornerRadius: 10)
            .fill(Color(nsColor: .controlBackgroundColor))
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(emphasized ? Color.accentColor : Color.primary.opacity(0.10), lineWidth: 1)
            }
    }

    private var header: some View {
        HStack(spacing: 11) {
            Image(systemName: "gearshape")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(width: 37, height: 37)
                .background(Color.accentColor.opacity(0.13), in: RoundedRectangle(cornerRadius: 10))
                .accessibilityHidden(true)

            Text("设置")
                .font(.system(size: 19, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Button("返回历史") { finish() }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("FastPasteShortcutSettingsBack")
        }
    }

    private func keyboardGuide(_ label: String, keys: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 12))
            Spacer(minLength: 0)
            keycap(keys)
        }
        .frame(height: 30)
        .accessibilityElement(children: .combine)
    }

    private func keycap(_ value: String, emphasized: Bool = false) -> some View {
        Text(value)
            .font(.system(size: emphasized ? 13 : 11, weight: .medium, design: .monospaced))
            .foregroundStyle(emphasized ? Color.accentColor : Color.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(
                emphasized ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.055),
                in: RoundedRectangle(cornerRadius: 5)
            )
    }

    private func handleKeyDown(_ event: NSEvent) -> Bool {
        let keyCode = event.keyCode
        let modifiers = event.modifierFlags.intersection([.shift, .control, .option, .command])
        if keyCode == UInt16(kVK_Escape), modifiers.isEmpty {
            if preferences.isRecording { preferences.cancelRecording() } else { finish() }
            return true
        }
        guard preferences.isRecording else { return false }
        if !event.isARepeat {
            preferences.record(keyCode: keyCode, modifierFlags: modifiers)
        }
        return true
    }

    private func finish() {
        preferences.cancelRecording()
        onDone()
    }
}

private struct ShortcutCaptureView: NSViewRepresentable {
    var handleEvent: (NSEvent) -> Bool

    func makeNSView(context: Context) -> CaptureView { CaptureView() }

    func updateNSView(_ view: CaptureView, context: Context) {
        view.handleEvent = handleEvent
    }

    final class CaptureView: NSView {
        var handleEvent: ((NSEvent) -> Bool)?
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
                      window.isVisible, window.isKeyWindow else { return event }
                return self.handleEvent?(event) == true ? nil : event
            }
        }
    }
}
