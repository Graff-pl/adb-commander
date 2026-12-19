import AdbCommanderCore
import AppKit

@MainActor
final class SettingsWindowController: NSWindowController, NSTextFieldDelegate {
	private let session: AdbSession
	private let currentLabel: NSTextField = NSTextField(wrappingLabelWithString: "")
	private let overrideField: NSTextField = NSTextField()

	init(session: AdbSession) {
		self.session = session
		let window: NSWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 190), styleMask: [.titled, .closable], backing: .buffered, defer: false)
		window.title = String(localized: "Settings")
		super.init(window: window)
		buildContent()
		session.addObserver { [weak self] () -> Void in
			self?.updateCurrent()
		}
	}

	@available(*, unavailable)
	required init?(coder: NSCoder) {
		fatalError("init(coder:) is not supported")
	}

	func present() {
		updateCurrent()
		overrideField.stringValue = AppSettings.adbPathOverride ?? ""
		window?.center()
		showWindow(nil)
		window?.makeKeyAndOrderFront(nil)
	}

	private func buildContent() {
		let overrideTitle: NSTextField = NSTextField(labelWithString: String(localized: "adb path (leave empty for automatic detection):"))
		overrideField.placeholderString = "/path/to/platform-tools/adb"
		overrideField.delegate = self
		let chooseButton: NSButton = NSButton(title: String(localized: "Choose…"), target: self, action: #selector(chooseAdb(_:)))
		let row: NSStackView = NSStackView(views: [overrideField, chooseButton])
		row.orientation = .horizontal
		let note: NSTextField = NSTextField(labelWithString: String(localized: "Restart the app after changing the adb path."))
		note.textColor = .secondaryLabelColor
		let stack: NSStackView = NSStackView(views: [currentLabel, overrideTitle, row, note])
		stack.orientation = .vertical
		stack.alignment = .leading
		stack.spacing = 10
		stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
		stack.translatesAutoresizingMaskIntoConstraints = false
		let content: NSView = NSView()
		content.addSubview(stack)
		NSLayoutConstraint.activate([
			stack.topAnchor.constraint(equalTo: content.topAnchor),
			stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
			stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
			stack.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor),
			row.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -40),
			currentLabel.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -40),
		])
		window?.contentView = content
	}

	private func updateCurrent() {
		switch session.resolution {
		case .resolving:
			currentLabel.stringValue = String(localized: "Looking for adb…")
		case .ready(let candidate):
			currentLabel.stringValue = String(format: String(localized: "Using adb: %1$@ (version %2$@)"), candidate.path, candidate.version.release)
		case .conflict(let serverProtocolVersion, _):
			currentLabel.stringValue = String(format: String(localized: "An adb server of another version is running (server protocol %d)."), serverProtocolVersion)
		case .noneFound:
			currentLabel.stringValue = String(localized: "adb not found. Set its path in Settings.")
		}
	}

	func controlTextDidEndEditing(_ notification: Notification) {
		saveOverride(overrideField.stringValue)
	}

	@objc private func chooseAdb(_ sender: Any?) {
		guard let window: NSWindow = window else {
			return
		}
		let panel: NSOpenPanel = NSOpenPanel()
		panel.canChooseFiles = true
		panel.canChooseDirectories = false
		panel.allowsMultipleSelection = false
		panel.treatsFilePackagesAsDirectories = true
		panel.message = String(localized: "Choose the adb executable")
		panel.beginSheetModal(for: window) { [weak self] (response: NSApplication.ModalResponse) -> Void in
			guard response == .OK, let url: URL = panel.url else {
				return
			}
			self?.overrideField.stringValue = url.path
			self?.saveOverride(url.path)
		}
	}

	private func saveOverride(_ value: String) {
		let trimmed: String = value.trimmingCharacters(in: .whitespacesAndNewlines)
		AppSettings.adbPathOverride = trimmed.isEmpty ? nil : trimmed
	}
}
