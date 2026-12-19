import AppKit

@MainActor
final class ButtonBarView: NSView {
	let copyButton: NSButton = NSButton(title: String(localized: "F5 Copy"), target: nil, action: nil)
	let moveButton: NSButton = NSButton(title: String(localized: "F6 Move"), target: nil, action: nil)
	let newFolderButton: NSButton = NSButton(title: String(localized: "F7 New Folder"), target: nil, action: nil)
	let deleteButton: NSButton = NSButton(title: String(localized: "F8 Delete"), target: nil, action: nil)
	let renameButton: NSButton = NSButton(title: String(localized: "⇧F6 Rename"), target: nil, action: nil)
	let selectionLabel: NSTextField = NSTextField(labelWithString: "")

	override init(frame frameRect: NSRect) {
		super.init(frame: frameRect)
		let buttons: [NSButton] = [copyButton, moveButton, newFolderButton, deleteButton, renameButton]
		for button: NSButton in buttons {
			button.bezelStyle = .rounded
		}
		selectionLabel.textColor = .secondaryLabelColor
		let spacer: NSView = NSView()
		spacer.setContentHuggingPriority(.init(1), for: .horizontal)
		let stack: NSStackView = NSStackView(views: buttons + [spacer, selectionLabel])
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
