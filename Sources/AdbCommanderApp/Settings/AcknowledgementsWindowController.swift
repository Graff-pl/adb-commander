import AppKit

@MainActor
final class AcknowledgementsWindowController: NSWindowController {
	init() {
		let window: NSWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 520), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
		window.title = String(localized: "Acknowledgements", bundle: .localization)
		super.init(window: window)
		let scrollView: NSScrollView = NSScrollView(frame: window.contentLayoutRect)
		scrollView.hasVerticalScroller = true
		scrollView.autoresizingMask = [.width, .height]
		let textView: NSTextView = NSTextView(frame: scrollView.bounds)
		textView.isEditable = false
		textView.autoresizingMask = [.width]
		textView.font = .monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
		textView.textContainerInset = NSSize(width: 10, height: 10)
		textView.string = AcknowledgementsWindowController.noticeText()
		scrollView.documentView = textView
		window.contentView = scrollView
	}

	@available(*, unavailable)
	required init?(coder: NSCoder) {
		fatalError("init(coder:) is not supported")
	}

	func present() {
		window?.center()
		showWindow(nil)
		window?.makeKeyAndOrderFront(nil)
	}

	static func noticeText() -> String {
		let header: String = String(localized: "ADB Commander bundles the adb tool from Android SDK Platform-Tools (Apache License 2.0). Its license notice follows.", bundle: .localization)
		guard let url: URL = Bundle.main.url(forResource: "NOTICE-adb", withExtension: "txt"), let notice: String = try? String(contentsOf: url, encoding: .utf8) else {
			return String(localized: "adb is not bundled in this build.", bundle: .localization)
		}
		return header + "\n\n" + notice
	}
}
