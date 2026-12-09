import AppKit
@preconcurrency import ApplicationServices
import Carbon.HIToolbox
import Combine
import CoreGraphics

struct PasteTarget {
    let pid: pid_t
    let focusedElement: AXUIElement
    let selection: CFRange?

    fileprivate func matches(_ current: PasteTarget) -> Bool {
        guard pid == current.pid, CFEqual(focusedElement, current.focusedElement) else { return false }
        guard let selection else { return true }
        guard let currentSelection = current.selection else { return false }
        return selection.location == currentSelection.location && selection.length == currentSelection.length
    }
}

@MainActor
final class DirectPaste: ObservableObject {
    struct Environment {
        let hasPermission: () -> Bool
        let requestPermission: () -> Void
        let frontmostPID: () -> pid_t?
        let target: (pid_t) -> PasteTarget?
        let sendPaste: (pid_t) -> Void

        @MainActor
        static var desktop: Self {
            Self(
                hasPermission: { AXIsProcessTrusted() && CGPreflightPostEventAccess() },
                requestPermission: {
                    if !AXIsProcessTrusted() {
                        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
                        _ = AXIsProcessTrustedWithOptions(options as CFDictionary)
                    } else if !CGPreflightPostEventAccess() {
                        _ = CGRequestPostEventAccess()
                    }
                    // The prompt may not be shown again after a previous denial.
                    if let settings = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility") {
                        NSWorkspace.shared.open(settings)
                    }
                },
                frontmostPID: { NSWorkspace.shared.frontmostApplication?.processIdentifier },
                target: DesktopPaste.focusedTarget,
                sendPaste: DesktopPaste.send
            )
        }
    }

    @Published private(set) var isEnabled: Bool
    @Published private(set) var isTrusted: Bool

    private static let preferenceKey = "clipMemo.directPaste.enabled"
    private let defaults: UserDefaults
    private let environment: Environment
    private var pendingPaste: Task<Void, Never>?

    init(defaults: UserDefaults = .standard, environment: Environment? = nil) {
        let environment = environment ?? .desktop
        self.defaults = defaults
        self.environment = environment
        isEnabled = defaults.object(forKey: Self.preferenceKey) as? Bool ?? true
        isTrusted = environment.hasPermission()
    }

    func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
        defaults.set(enabled, forKey: Self.preferenceKey)
        if !enabled { cancelPending() }
    }

    func refreshPermission() {
        let trusted = environment.hasPermission()
        if isTrusted != trusted { isTrusted = trusted }
    }

    func requestPermission() {
        environment.requestPermission()
        refreshPermission()
    }

    func captureTarget() -> PasteTarget? {
        refreshPermission()
        guard isEnabled, isTrusted,
              let pid = environment.frontmostPID(), pid > 0,
              pid != ProcessInfo.processInfo.processIdentifier else { return nil }
        return environment.target(pid)
    }

    func paste(to target: PasteTarget?, whileClipboardIsCurrent: @escaping @MainActor () -> Bool) {
        cancelPending()
        guard let target, isEnabled, isTrusted else { return }
        pendingPaste = Task { [weak self] in
            // OrderOut releases the panel's keyboard focus on a later run-loop turn.
            for attempt in 0..<6 {
                try? await Task.sleep(nanoseconds: attempt == 0 ? 75_000_000 : 45_000_000)
                guard !Task.isCancelled, let self, self.isEnabled, whileClipboardIsCurrent() else { return }
                self.refreshPermission()
                guard self.isTrusted else { return }
                let activePID = self.environment.frontmostPID()
                if activePID == nil || activePID == ProcessInfo.processInfo.processIdentifier { continue }
                guard activePID == target.pid,
                      let current = self.environment.target(target.pid), target.matches(current),
                      self.environment.frontmostPID() == target.pid,
                      whileClipboardIsCurrent() else { return }
                self.environment.sendPaste(target.pid)
                return
            }
        }
    }

    func cancelPending() {
        pendingPaste?.cancel()
        pendingPaste = nil
    }
}

private enum DesktopPaste {
    private static let textRoles: Set<String> = [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole]

    static func focusedTarget(pid: pid_t) -> PasteTarget? {
        guard !IsSecureEventInputEnabled() else { return nil }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.10)
        guard let rawFocus = attribute(kAXFocusedUIElementAttribute, of: app),
              CFGetTypeID(rawFocus) == AXUIElementGetTypeID() else { return nil }
        let focused = rawFocus as! AXUIElement
        AXUIElementSetMessagingTimeout(focused, 0.10)

        var focusedPID: pid_t = 0
        guard AXUIElementGetPid(focused, &focusedPID) == .success, focusedPID == pid,
              let role = attribute(kAXRoleAttribute, of: focused) as? String,
              attribute(kAXSubroleAttribute, of: focused) as? String != kAXSecureTextFieldSubrole,
              attribute(kAXEnabledAttribute, of: focused) as? Bool != false else { return nil }

        let selection = selectionRange(of: focused)
        // Some editors expose a writable text value but no selected range.
        guard textRoles.contains(role),
              (selection != nil || isSettable(kAXValueAttribute, of: focused)) else { return nil }
        return PasteTarget(pid: pid, focusedElement: focused, selection: selection)
    }

    static func send(to pid: pid_t) {
        guard !IsSecureEventInputEnabled(), let key = pasteKeyCode(),
              let source = CGEventSource(stateID: .privateState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false) else { return }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.postToPid(pid)
        up.postToPid(pid)
    }

    private static func attribute(_ name: String, of element: AXUIElement) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &result) == .success else { return nil }
        return result
    }

    private static func isSettable(_ name: String, of element: AXUIElement) -> Bool {
        var result = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(element, name as CFString, &result) == .success && result.boolValue
    }

    private static func selectionRange(of element: AXUIElement) -> CFRange? {
        guard let value = attribute(kAXSelectedTextRangeAttribute, of: element),
              CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        guard AXValueGetValue(value as! AXValue, .cfRange, &range), range.location >= 0, range.length >= 0 else {
            return nil
        }
        return range
    }

    private static func pasteKeyCode() -> CGKeyCode? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData),
              let bytes = CFDataGetBytePtr(Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue()) else {
            return nil
        }
        let layout = UnsafeRawPointer(bytes).assumingMemoryBound(to: UCKeyboardLayout.self)
        // Command can use a different letter mapping from regular typing (e.g. Dvorak–QWERTY).
        let commandModifiers = UInt32(cmdKey >> 8)
        var characters = [UniChar](repeating: 0, count: 4)
        for key: CGKeyCode in 0..<128 {
            var state: UInt32 = 0
            var length = 0
            let status = UCKeyTranslate(
                layout, key, UInt16(kUCKeyActionDown), commandModifiers,
                UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysMask), &state,
                characters.count, &length, &characters
            )
            if status == noErr, length == 1, characters[0] == 118 || characters[0] == 86 { return key }
        }
        return nil
    }
}
