import AdbCommanderCore
import AppKit

@MainActor
final class DevicePanelHeaderView: NSView {
	var onSelectDevice: ((String) -> Void)?
	var onChooseAdb: (() -> Void)?
	var onRestartServer: (() -> Void)?
	private let popup: NSPopUpButton = NSPopUpButton(frame: .zero, pullsDown: false)
	private let chooseAdbButton: NSButton = NSButton(title: String(localized: "Choose adb…", bundle: .localization), target: nil, action: nil)
	private let restartButton: NSButton = NSButton(title: String(localized: "Restart adb server…", bundle: .localization), target: nil, action: nil)
	private var serials: [String] = []

	override init(frame frameRect: NSRect) {
		super.init(frame: frameRect)
		popup.target = self
		popup.action = #selector(popupChanged(_:))
		popup.controlSize = .small
		popup.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
		for button: NSButton in [chooseAdbButton, restartButton] {
			button.controlSize = .small
			button.bezelStyle = .rounded
			button.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
			button.target = self
			button.isHidden = true
		}
		chooseAdbButton.action = #selector(chooseAdb(_:))
		restartButton.action = #selector(restartServer(_:))
		let label: NSTextField = NSTextField(labelWithString: String(localized: "Phone", bundle: .localization))
		label.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
		let stack: NSStackView = NSStackView(views: [label, popup, chooseAdbButton, restartButton])
		stack.orientation = .horizontal
		stack.spacing = 8
		stack.translatesAutoresizingMaskIntoConstraints = false
		popup.setContentHuggingPriority(.defaultLow, for: .horizontal)
		popup.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
		addSubview(stack)
		NSLayoutConstraint.activate([
			stack.leadingAnchor.constraint(equalTo: leadingAnchor),
			stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
			stack.centerYAnchor.constraint(equalTo: centerYAnchor),
			popup.widthAnchor.constraint(greaterThanOrEqualToConstant: 200),
		])
	}

	@available(*, unavailable)
	required init?(coder: NSCoder) {
		fatalError("init(coder:) is not supported")
	}

	func update(snapshot: DeviceSnapshot) {
		serials = snapshot.devices.map(\.serial)
		popup.removeAllItems()
		if snapshot.devices.isEmpty {
			popup.addItem(withTitle: String(localized: "No phone", bundle: .localization))
			popup.isEnabled = false
		} else {
			for device: AdbDevice in snapshot.devices {
				popup.addItem(withTitle: device.displayName)
			}
			popup.isEnabled = snapshot.devices.count > 1
		}
		switch snapshot.state {
		case .ready(let device), .unauthorized(let device), .offline(let device):
			if let index: Int = serials.firstIndex(of: device.serial) {
				popup.selectItem(at: index)
			}
		case .noDevice, .adbConflict, .error:
			break
		}
		let isConflict: Bool
		if case .adbConflict = snapshot.state {
			isConflict = true
		} else {
			isConflict = false
		}
		chooseAdbButton.isHidden = !isConflict
		restartButton.isHidden = !isConflict
	}

	@objc private func popupChanged(_ sender: NSPopUpButton) {
		let index: Int = sender.indexOfSelectedItem
		guard index >= 0, index < serials.count else {
			return
		}
		onSelectDevice?(serials[index])
	}

	@objc private func chooseAdb(_ sender: Any?) {
		onChooseAdb?()
	}

	@objc private func restartServer(_ sender: Any?) {
		onRestartServer?()
	}
}
