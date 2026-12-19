import AppKit

@MainActor
final class PanelOutlineView: NSOutlineView {
	var onBecomeActive: (() -> Void)?
	var onTab: (() -> Void)?
	var onReturn: (() -> Void)?

	override func becomeFirstResponder() -> Bool {
		let accepted: Bool = super.becomeFirstResponder()
		if accepted {
			onBecomeActive?()
		}
		return accepted
	}

	override func keyDown(with event: NSEvent) {
		let modifiers: NSEvent.ModifierFlags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
		if event.keyCode == 48 && modifiers.subtracting(.shift).isEmpty {
			onTab?()
			return
		}
		if (event.keyCode == 36 || event.keyCode == 76) && modifiers.isEmpty {
			onReturn?()
			return
		}
		if event.keyCode == 125 && modifiers.subtracting([.function, .numericPad]) == .command {
			onReturn?()
			return
		}
		super.keyDown(with: event)
	}
}
