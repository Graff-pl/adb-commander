import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
	private var window: NSWindow?

	func applicationDidFinishLaunching(_ notification: Notification) {
		let window: NSWindow = NSWindow(
			contentRect: NSRect(x: 0, y: 0, width: 1200, height: 750),
			styleMask: [.titled, .closable, .miniaturizable, .resizable],
			backing: .buffered,
			defer: false
		)
		window.title = "ADB Commander"
		window.center()
		window.makeKeyAndOrderFront(nil)
		self.window = window
		NSApplication.shared.activate()
	}

	func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
		return true
	}
}
