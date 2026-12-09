import AppKit
import Carbon.HIToolbox
import Combine

struct ShortcutKey: Codable, Equatable {
    let keyCode: UInt16
    let modifiers: UInt32

    static let initial = ShortcutKey(
        keyCode: UInt16(kVK_ANSI_V),
        modifiers: UInt32(controlKey | shiftKey | cmdKey)
    )

    init(keyCode: UInt16, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    init(keyCode: UInt16, eventFlags: NSEvent.ModifierFlags) {
        var flags: UInt32 = 0
        if eventFlags.contains(.control) { flags |= UInt32(controlKey) }
        if eventFlags.contains(.option) { flags |= UInt32(optionKey) }
        if eventFlags.contains(.shift) { flags |= UInt32(shiftKey) }
        if eventFlags.contains(.command) { flags |= UInt32(cmdKey) }
        self.init(keyCode: keyCode, modifiers: flags)
    }

    var validationMessage: String? {
        let supported = UInt32(controlKey | optionKey | shiftKey | cmdKey)
        guard modifiers & ~supported == 0,
              modifiers & UInt32(controlKey | optionKey | cmdKey) != 0 else {
            return "请搭配 Control、Option 或 Command。"
        }
        guard modifiers != UInt32(cmdKey) else {
            return "请再加一个修饰键，保留常用的 Command 快捷键。"
        }
        guard keyName != nil else {
            return "请选择可输入的字符、方向键或功能键。"
        }
        return nil
    }

    var displayName: String {
        var prefix = ""
        if modifiers & UInt32(controlKey) != 0 { prefix += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { prefix += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { prefix += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { prefix += "⌘" }
        return prefix + (keyName ?? "键 \(keyCode)")
    }

    private var keyName: String? {
        if let namedKey = Self.keyNames[keyCode] { return namedKey }

        let inputSource = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue()
        guard let inputSource,
              let property = TISGetInputSourceProperty(inputSource, kTISPropertyUnicodeKeyLayoutData) else {
            return nil
        }
        let layoutData = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue()
        guard let layout = CFDataGetBytePtr(layoutData) else { return nil }

        var state: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 8)
        let result = characters.withUnsafeMutableBufferPointer { buffer in
            UCKeyTranslate(
                UnsafeRawPointer(layout).assumingMemoryBound(to: UCKeyboardLayout.self),
                keyCode, UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysMask), &state,
                buffer.count, &length, buffer.baseAddress
            )
        }
        guard result == noErr, length > 0 else { return nil }
        let label = String(decoding: characters.prefix(length), as: UTF16.self)
        guard label.unicodeScalars.allSatisfy({
            !CharacterSet.controlCharacters.contains($0) && !CharacterSet.whitespacesAndNewlines.contains($0)
        }) else { return nil }
        return label.uppercased()
    }

    private static let keyNames: [UInt16: String] = [
        UInt16(kVK_Space): "空格",
        UInt16(kVK_Tab): "⇥",
        UInt16(kVK_Return): "↵",
        UInt16(kVK_Delete): "⌫",
        UInt16(kVK_ForwardDelete): "⌦",
        UInt16(kVK_LeftArrow): "←",
        UInt16(kVK_RightArrow): "→",
        UInt16(kVK_UpArrow): "↑",
        UInt16(kVK_DownArrow): "↓",
        UInt16(kVK_Home): "Home",
        UInt16(kVK_End): "End",
        UInt16(kVK_PageUp): "Page Up",
        UInt16(kVK_PageDown): "Page Down",
        UInt16(kVK_F1): "F1",
        UInt16(kVK_F2): "F2",
        UInt16(kVK_F3): "F3",
        UInt16(kVK_F4): "F4",
        UInt16(kVK_F5): "F5",
        UInt16(kVK_F6): "F6",
        UInt16(kVK_F7): "F7",
        UInt16(kVK_F8): "F8",
        UInt16(kVK_F9): "F9",
        UInt16(kVK_F10): "F10",
        UInt16(kVK_F11): "F11",
        UInt16(kVK_F12): "F12",
        UInt16(kVK_F13): "F13",
        UInt16(kVK_F14): "F14",
        UInt16(kVK_F15): "F15",
        UInt16(kVK_F16): "F16",
        UInt16(kVK_F17): "F17",
        UInt16(kVK_F18): "F18",
        UInt16(kVK_F19): "F19",
        UInt16(kVK_F20): "F20",
        UInt16(kVK_ANSI_Keypad0): "小键盘 0",
        UInt16(kVK_ANSI_Keypad1): "小键盘 1",
        UInt16(kVK_ANSI_Keypad2): "小键盘 2",
        UInt16(kVK_ANSI_Keypad3): "小键盘 3",
        UInt16(kVK_ANSI_Keypad4): "小键盘 4",
        UInt16(kVK_ANSI_Keypad5): "小键盘 5",
        UInt16(kVK_ANSI_Keypad6): "小键盘 6",
        UInt16(kVK_ANSI_Keypad7): "小键盘 7",
        UInt16(kVK_ANSI_Keypad8): "小键盘 8",
        UInt16(kVK_ANSI_Keypad9): "小键盘 9"
    ]
}

@MainActor
final class ShortcutPreferences: ObservableObject {
    @Published private(set) var selected: ShortcutKey
    @Published private(set) var statusItemHint: String?
    @Published private(set) var isRecording = false
    @Published private(set) var message: String?

    private static let storageKey = "clipMemo.openHistoryShortcut"
    private static let unavailableMessage = "当前快捷键无法启用，请试试其他组合。"
    private let defaults: UserDefaults
    private var listener: CarbonShortcutListener?
    private var binding: CarbonShortcutBinding?
    private var nextID: UInt32 = 1

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.storageKey),
           let saved = try? JSONDecoder().decode(ShortcutKey.self, from: data),
           saved.validationMessage == nil {
            selected = saved
        } else {
            selected = .initial
        }
    }

    func start(onToggle: @escaping @MainActor () -> Void) {
        guard listener == nil else { return }
        listener = CarbonShortcutListener { [weak self] id in
            guard let self, self.binding?.id == id else { return }
            if self.isRecording {
                self.cancelRecording()
            } else {
                onToggle()
            }
        }
        apply(selected, persist: false)
    }

    func stop() {
        binding = nil
        listener = nil
        statusItemHint = nil
        isRecording = false
    }

    func beginRecording() {
        message = nil
        isRecording = true
    }

    func cancelRecording() {
        guard isRecording else { return }
        isRecording = false
        message = binding == nil ? Self.unavailableMessage : nil
    }

    func record(keyCode: UInt16, modifierFlags: NSEvent.ModifierFlags) {
        guard isRecording else { return }
        let key = ShortcutKey(keyCode: keyCode, eventFlags: modifierFlags)
        if let validationMessage = key.validationMessage {
            message = validationMessage
            return
        }
        apply(key)
    }

    func reset() {
        apply(.initial)
    }

    private func apply(_ key: ShortcutKey, persist: Bool = true) {
        if binding != nil, key == selected {
            isRecording = false
            message = nil
            return
        }
        guard listener != nil else {
            message = Self.unavailableMessage
            return
        }

        let id = nextID
        nextID &+= 1
        guard let replacement = CarbonShortcutBinding(key: key, id: id) else {
            message = "这组快捷键不可用，可能已被系统或其他应用占用。"
            return
        }

        // Keep the current binding until the system accepts its replacement.
        binding = replacement
        selected = key
        statusItemHint = key.displayName
        isRecording = false
        message = nil
        if persist, let data = try? JSONEncoder().encode(key) {
            defaults.set(data, forKey: Self.storageKey)
        }
    }
}

private final class CarbonShortcutBinding {
    static let signature: OSType = 0x434D454D // CMEM
    let id: UInt32
    private var registration: EventHotKeyRef?

    init?(key: ShortcutKey, id: UInt32) {
        self.id = id
        let status = RegisterEventHotKey(
            UInt32(key.keyCode), key.modifiers, EventHotKeyID(signature: Self.signature, id: id),
            GetApplicationEventTarget(), UInt32(kEventHotKeyExclusive), &registration
        )
        guard status == noErr, registration != nil else { return nil }
    }

    deinit {
        if let registration { UnregisterEventHotKey(registration) }
    }
}

private final class CarbonShortcutListener {
    private var handler: EventHandlerRef?
    private let onPress: @MainActor (UInt32) -> Void

    init?(onPress: @escaping @MainActor (UInt32) -> Void) {
        self.onPress = onPress
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, context in
                guard let event, let context else { return OSStatus(eventNotHandledErr) }
                var shortcutID = EventHotKeyID()
                let status = GetEventParameter(
                    event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                    nil, MemoryLayout<EventHotKeyID>.size, nil, &shortcutID
                )
                guard status == noErr,
                      shortcutID.signature == CarbonShortcutBinding.signature else {
                    return OSStatus(eventNotHandledErr)
                }
                let listener = Unmanaged<CarbonShortcutListener>.fromOpaque(context).takeUnretainedValue()
                let id = shortcutID.id
                DispatchQueue.main.async { listener.onPress(id) }
                return noErr
            },
            1, &eventType, Unmanaged.passUnretained(self).toOpaque(), &handler
        )
        guard status == noErr, handler != nil else { return nil }
    }

    deinit {
        if let handler { RemoveEventHandler(handler) }
    }
}
