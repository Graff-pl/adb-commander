import AdbCommanderCore
import AppKit

@MainActor
final class SettingsWindowController: NSWindowController, NSTextFieldDelegate {
	private let session: AdbSession
	private let currentLabel: NSTextField = NSTextField(wrappingLabelWithString: "")
	private let overrideField: NSTextField = NSTextField()
	private let languagePopUp: NSPopUpButton = NSPopUpButton()
	private let isOperationRunning: () -> Bool

	init(session: AdbSession, isOperationRunning: @escaping () -> Bool) {
		self.session = session
		self.isOperationRunning = isOperationRunning
		let window: NSWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 220), styleMask: [.titled, .closable], backing: .buffered, defer: false)
		window.title = String(localized: "Settings", bundle: .localization)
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
		selectStoredLanguage()
		window?.center()
		showWindow(nil)
		window?.makeKeyAndOrderFront(nil)
	}

	private func buildContent() {
		let languageTitle: NSTextField = NSTextField(labelWithString: String(localized: "Language:", bundle: .localization))
		for language in AppLanguage.allCases {
			languagePopUp.addItem(withTitle: Self.title(for: language))
		}
		languagePopUp.target = self
		languagePopUp.action = #selector(languageChanged(_:))
		let languageRow: NSStackView = NSStackView(views: [languageTitle, languagePopUp])
		languageRow.orientation = .horizontal
		let languageNote: NSTextField = NSTextField(labelWithString: String(localized: "The app restarts to apply the new language.", bundle: .localization))
		languageNote.textColor = .secondaryLabelColor
		let separator: NSBox = NSBox()
		separator.boxType = .separator
		let overrideTitle: NSTextField = NSTextField(labelWithString: String(localized: "adb path (leave empty for automatic detection):", bundle: .localization))
		overrideField.placeholderString = "/path/to/platform-tools/adb"
		overrideField.delegate = self
		let chooseButton: NSButton = NSButton(title: String(localized: "Choose…", bundle: .localization), target: self, action: #selector(chooseAdb(_:)))
		let row: NSStackView = NSStackView(views: [overrideField, chooseButton])
		row.orientation = .horizontal
		let note: NSTextField = NSTextField(labelWithString: String(localized: "Restart the app after changing the adb path.", bundle: .localization))
		note.textColor = .secondaryLabelColor
		let stack: NSStackView = NSStackView(views: [languageRow, languageNote, separator, currentLabel, overrideTitle, row, note])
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
			separator.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -40),
			currentLabel.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -40),
		])
		window?.contentView = content
	}

	private func updateCurrent() {
		switch session.resolution {
		case .resolving:
			currentLabel.stringValue = String(localized: "Looking for adb…", bundle: .localization)
		case .ready(let candidate):
			currentLabel.stringValue = String(format: String(localized: "Using adb: %1$@ (version %2$@)", bundle: .localization), candidate.path, candidate.version.release)
		case .conflict(let serverProtocolVersion, _):
			currentLabel.stringValue = String(format: String(localized: "An adb server of another version is running (server protocol %d).", bundle: .localization), serverProtocolVersion)
		case .noneFound:
			currentLabel.stringValue = String(localized: "adb not found. Set its path in Settings.", bundle: .localization)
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
		panel.message = String(localized: "Choose the adb executable", bundle: .localization)
		panel.beginSheetModal(for: window) { [weak self] (response: NSApplication.ModalResponse) -> Void in
			guard response == .OK, let url: URL = panel.url else {
				return
			}
			self?.overrideField.stringValue = url.path
			self?.saveOverride(url.path)
		}
	}

	private static func title(for language: AppLanguage) -> String {
		switch language {
		case .system:
			return String(localized: "System default", bundle: .localization)
		case .english:
			return "English"
		case .polish:
			return "Polski"
		}
	}

	private func selectStoredLanguage() {
		let stored: AppLanguage = AppRelauncher.languageStore.load()
		if let index: Int = AppLanguage.allCases.firstIndex(of: stored) {
			languagePopUp.selectItem(at: index)
		}
	}

	@objc private func languageChanged(_ sender: NSPopUpButton) {
		let index: Int = sender.indexOfSelectedItem
		guard index >= 0, index < AppLanguage.allCases.count, let window: NSWindow = window else {
			return
		}
		let selected: AppLanguage = AppLanguage.allCases[index]
		let store: AppLanguageStore = AppRelauncher.languageStore
		if selected == store.load() {
			return
		}
		store.save(selected)
		Task { @MainActor [weak self] () -> Void in
			await self?.applyLanguageChange(on: window)
		}
	}

	private func applyLanguageChange(on window: NSWindow) async {
		if isOperationRunning() {
			let shouldRestart: Bool = await Sheets.confirm(on: window, message: String(localized: "An operation is in progress.", bundle: .localization), detail: String(localized: "Restarting now stops it. Choose Cancel to apply the new language the next time the app starts.", bundle: .localization), confirmTitle: String(localized: "Restart Now", bundle: .localization), style: .warning)
			if !shouldRestart {
				return
			}
		}
		do {
			try AppRelauncher.relaunch()
		} catch {
			await Sheets.showError(on: window, error: error)
		}
	}

	private func saveOverride(_ value: String) {
		let trimmed: String = value.trimmingCharacters(in: .whitespacesAndNewlines)
		AppSettings.adbPathOverride = trimmed.isEmpty ? nil : trimmed
	}
}
