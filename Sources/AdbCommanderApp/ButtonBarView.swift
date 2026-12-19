import AppKit

@MainActor
final class ButtonBarView: NSView {
	let viewButton: NSButton = NSButton(title: String(localized: "F3 View", bundle: .localization), target: nil, action: nil)
	let editButton: NSButton = NSButton(title: String(localized: "F4 Edit", bundle: .localization), target: nil, action: nil)
	let copyButton: NSButton = NSButton(title: String(localized: "F5 Copy", bundle: .localization), target: nil, action: nil)
	let moveButton: NSButton = NSButton(title: String(localized: "F6 Move", bundle: .localization), target: nil, action: nil)
	let newFolderButton: NSButton = NSButton(title: String(localized: "F7 New Folder", bundle: .localization), target: nil, action: nil)
	let deleteButton: NSButton = NSButton(title: String(localized: "F8 Delete", bundle: .localization), target: nil, action: nil)
	let renameButton: NSButton = NSButton(title: String(localized: "⇧F6 Rename", bundle: .localization), target: nil, action: nil)
	let statusLabel: NSTextField = NSTextField(labelWithString: "")
	let selectionLabel: NSTextField = NSTextField(labelWithString: "")

	override init(frame frameRect: NSRect) {
		super.init(frame: frameRect)
		let buttons: [NSButton] = [viewButton, editButton, copyButton, moveButton, newFolderButton, deleteButton, renameButton]
		for button: NSButton in buttons {
			button.bezelStyle = .rounded
		}
		selectionLabel.textColor = .secondaryLabelColor
		statusLabel.textColor = .secondaryLabelColor
		statusLabel.lineBreakMode = .byTruncatingMiddle
		statusLabel.setContentCompressionResistancePriority(.init(1), for: .horizontal)
		let spacer: NSView = NSView()
		spacer.setContentHuggingPriority(.init(1), for: .horizontal)
		let stack: NSStackView = NSStackView(views: buttons + [spacer, statusLabel, selectionLabel])
		stack.orientation = .horizontal
		stack.spacing = 8
		stack.translatesAutoresizingMaskIntoConstraints = false
		addSubview(stack)
		NSLayoutConstraint.activate([
			stack.topAnchor.constraint(equalTo: topAnchor),
			stack.bottomAnchor.constraint(equalTo: bottomAnchor),
			stack.leadingAnchor.constraint(equalTo: leadingAnchor),
			stack.trailingAnchor.constraint(equalTo: trailingAnchor),
		])
	}

	@available(*, unavailable)
	required init?(coder: NSCoder) {
		fatalError("init(coder:) is not supported")
	}
}
