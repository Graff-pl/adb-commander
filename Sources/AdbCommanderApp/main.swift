import AppKit

MainActor.assumeIsolated {
	let application: NSApplication = NSApplication.shared
	let delegate: AppDelegate = AppDelegate()
	application.delegate = delegate
	application.setActivationPolicy(.regular)
	application.run()
}
