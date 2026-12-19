import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
	private let session: AdbSession = AdbSession()
	private var mainWindowController: MainWindowController?
	private lazy var settingsWindowController: SettingsWindowController = SettingsWindowController(session: session)
	private lazy var acknowledgementsWindowController: AcknowledgementsWindowController = AcknowledgementsWindowController()

	func applicationDidFinishLaunching(_ notification: Notification) {
		let controller: MainWindowController = MainWindowController(session: session)
		mainWindowController = controller
		controller.openSettings = { [weak self] () -> Void in
			self?.showSettings(nil)
		}
		NSApplication.shared.mainMenu = MainMenu.build(appDelegate: self, windowController: controller)
		controller.showWindow(nil)
		controller.start()
		session.start()
		NSApplication.shared.activate()
	}

	@objc func showSettings(_ sender: Any?) {
		settingsWindowController.present()
	}

	@objc func showAcknowledgements(_ sender: Any?) {
		acknowledgementsWindowController.present()
	}

	func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
		return true
	}
}
