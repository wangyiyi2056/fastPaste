import AppKit

@main
enum CaretCrate {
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
