import AppKit

@main
enum FastPaste {
    @MainActor
    static func main() {
        let application = NSApplication.shared
        let delegate = AppDelegate(store: ClipboardStore())
        application.delegate = delegate
        withExtendedLifetime(delegate) {
            application.run()
        }
    }
}
