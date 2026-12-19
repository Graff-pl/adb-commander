import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
	private let session: AdbSession = AdbSession()
	private var mainWindowController: MainWindowController?

	func applicationDidFinishLaunching(_ notification: Notification) {
		let controller: MainWindowController = MainWindowController(session: session)
		mainWindowController = controller
		NSApplication.shared.mainMenu = MainMenu.build(appDelegate: self, windowController: controller)
		controller.showWindow(nil)
		controller.start()
		session.start()
		NSApplication.shared.activate()
	}

	func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
		return true
	}
}
