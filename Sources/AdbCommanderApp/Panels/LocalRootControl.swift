import AdbCommanderCore
import AppKit

@MainActor
final class LocalRootControl: NSView {
	var onChooseRoot: ((String) -> Void)?
	private let popup: NSPopUpButton = NSPopUpButton(frame: .zero, pullsDown: false)
	private let chooseButton: NSButton = NSButton(title: String(localized: "Choose Root Folder…", bundle: .localization), target: nil, action: nil)
	private var chain: [String] = []

	override init(frame frameRect: NSRect) {
		super.init(frame: frameRect)
		popup.target = self
		popup.action = #selector(popupChanged(_:))
		popup.controlSize = .small
		popup.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
		chooseButton.target = self
		chooseButton.action = #selector(chooseFolder(_:))
		chooseButton.controlSize = .small
		chooseButton.bezelStyle = .rounded
		chooseButton.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
		let label: NSTextField = NSTextField(labelWithString: String(localized: "Mac", bundle: .localization))
		label.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
		let stack: NSStackView = NSStackView(views: [label, popup, chooseButton])
		stack.orientation = .horizontal
		stack.spacing = 8
		stack.translatesAutoresizingMaskIntoConstraints = false
		popup.setContentHuggingPriority(.defaultLow, for: .horizontal)
		popup.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
		addSubview(stack)
		NSLayoutConstraint.activate([
			stack.leadingAnchor.constraint(equalTo: leadingAnchor),
			stack.trailingAnchor.constraint(equalTo: trailingAnchor),
			stack.centerYAnchor.constraint(equalTo: centerYAnchor),
			popup.widthAnchor.constraint(greaterThanOrEqualToConstant: 200),
		])
	}

	@available(*, unavailable)
	required init?(coder: NSCoder) {
		fatalError("init(coder:) is not supported")
	}

	func setRoot(_ path: String) {
		var paths: [String] = [path]
		var current: String = path
		while current != "/" {
			current = RemotePath.parent(current)
			paths.append(current)
		}
		chain = paths
		popup.removeAllItems()
		for item: String in paths {
			popup.addItem(withTitle: item == "/" ? "/" : (item as NSString).abbreviatingWithTildeInPath)
			popup.lastItem?.image = NSWorkspace.shared.icon(forFile: item)
			popup.lastItem?.image?.size = NSSize(width: 16, height: 16)
		}
		popup.selectItem(at: 0)
	}

	@objc private func popupChanged(_ sender: NSPopUpButton) {
		let index: Int = sender.indexOfSelectedItem
		guard index > 0, index < chain.count else {
			return
		}
		onChooseRoot?(chain[index])
	}

	@objc private func chooseFolder(_ sender: Any?) {
		let panel: NSOpenPanel = NSOpenPanel()
		panel.canChooseDirectories = true
		panel.canChooseFiles = false
		panel.allowsMultipleSelection = false
		panel.directoryURL = URL(filePath: chain.first ?? NSHomeDirectory())
		guard let window: NSWindow = self.window else {
			return
		}
		panel.beginSheetModal(for: window) { [weak self] (response: NSApplication.ModalResponse) -> Void in
			guard response == .OK, let url: URL = panel.url else {
				return
			}
			self?.onChooseRoot?(url.path)
		}
	}
}
