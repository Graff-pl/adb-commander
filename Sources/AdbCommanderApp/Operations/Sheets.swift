import AdbCommanderCore
import AppKit

@MainActor
enum Sheets {
	static func confirm(on window: NSWindow, message: String, detail: String, confirmTitle: String, style: NSAlert.Style = .informational) async -> Bool {
		let alert: NSAlert = NSAlert()
		alert.alertStyle = style
		alert.messageText = message
		alert.informativeText = detail
		alert.addButton(withTitle: confirmTitle)
		alert.addButton(withTitle: String(localized: "Cancel", bundle: .localization))
		return await present(alert, on: window) == .alertFirstButtonReturn
	}

	static func askName(on window: NSWindow, message: String, defaultName: String, confirmTitle: String) async -> String? {
		let alert: NSAlert = NSAlert()
		alert.messageText = message
		alert.addButton(withTitle: confirmTitle)
		alert.addButton(withTitle: String(localized: "Cancel", bundle: .localization))
		let field: NSTextField = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
		field.stringValue = defaultName
		alert.accessoryView = field
		alert.window.initialFirstResponder = field
		guard await present(alert, on: window) == .alertFirstButtonReturn else {
			return nil
		}
		let name: String = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
		return name.isEmpty ? nil : name
	}

	static func askConflict(on window: NSWindow, conflict: Conflict) async -> ConflictChoice {
		let alert: NSAlert = NSAlert()
		alert.alertStyle = .warning
		alert.messageText = String(format: String(localized: "“%@” already exists in the target folder.", bundle: .localization), conflict.existing.name)
		alert.informativeText = conflict.existing.path
		for title: String in [String(localized: "Replace", bundle: .localization), String(localized: "Skip", bundle: .localization), String(localized: "Replace All", bundle: .localization), String(localized: "Skip All", bundle: .localization), String(localized: "Cancel", bundle: .localization)] {
			alert.addButton(withTitle: title)
		}
		switch await present(alert, on: window).rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue {
		case 0:
			return .replace
		case 1:
			return .skip
		case 2:
			return .replaceAll
		case 3:
			return .skipAll
		default:
			return .cancel
		}
	}

	static func showReport(on window: NSWindow, report: TransferReport) async {
		if report.failures.isEmpty && report.skippedPaths.isEmpty && !report.wasCancelled {
			return
		}
		let alert: NSAlert = NSAlert()
		alert.alertStyle = report.failures.isEmpty ? .informational : .warning
		if report.wasCancelled {
			alert.messageText = String(format: String(localized: "Cancelled after %d files.", bundle: .localization), report.completedFiles)
		} else {
			alert.messageText = String(format: String(localized: "Finished: %1$d files copied, %2$d failed, %3$d skipped.", bundle: .localization), report.completedFiles, report.failures.count, report.skippedPaths.count)
		}
		var lines: [String] = report.failures.map { (failure: TransferFailure) -> String in "✗ \(failure.path)\n   \(Messages.text(for: failure.error))" }
		lines += report.skippedPaths.map { (path: String) -> String in "– \(path)" }
		if !lines.isEmpty {
			alert.accessoryView = scrollingText(lines.joined(separator: "\n"))
		}
		_ = await present(alert, on: window)
	}

	static func showError(on window: NSWindow, error: Error) async {
		let alert: NSAlert = NSAlert()
		alert.alertStyle = .warning
		alert.messageText = Messages.text(for: error)
		_ = await present(alert, on: window)
	}

	static func present(_ alert: NSAlert, on window: NSWindow) async -> NSApplication.ModalResponse {
		return await withCheckedContinuation { (continuation: CheckedContinuation<NSApplication.ModalResponse, Never>) -> Void in
			alert.beginSheetModal(for: window) { (response: NSApplication.ModalResponse) -> Void in
				continuation.resume(returning: response)
			}
		}
	}

	private static func scrollingText(_ text: String) -> NSView {
		let scrollView: NSScrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 460, height: 180))
		scrollView.hasVerticalScroller = true
		scrollView.borderType = .bezelBorder
		let textView: NSTextView = NSTextView(frame: scrollView.bounds)
		textView.isEditable = false
		textView.font = .monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
		textView.string = text
		textView.autoresizingMask = [.width]
		scrollView.documentView = textView
		return scrollView
	}
}

@MainActor
final class ProgressSheet {
	let window: NSWindow
	var onCancel: (() -> Void)?
	private let titleLabel: NSTextField = NSTextField(labelWithString: "")
	private let pathLabel: NSTextField = NSTextField(labelWithString: "")
	private let countLabel: NSTextField = NSTextField(labelWithString: "")
	private let indicator: NSProgressIndicator = NSProgressIndicator()
	private let byteFormatter: ByteCountFormatter = ByteCountFormatter()

	init(title: String) {
		window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 150), styleMask: [.titled], backing: .buffered, defer: false)
		titleLabel.stringValue = title
		titleLabel.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
		pathLabel.lineBreakMode = .byTruncatingMiddle
		pathLabel.textColor = .secondaryLabelColor
		countLabel.textColor = .secondaryLabelColor
		indicator.isIndeterminate = true
		indicator.style = .bar
		indicator.startAnimation(nil)
		let cancelButton: NSButton = NSButton(title: String(localized: "Cancel", bundle: .localization), target: nil, action: nil)
		cancelButton.keyEquivalent = "\u{1b}"
		cancelButton.target = self
		cancelButton.action = #selector(cancel(_:))
		let stack: NSStackView = NSStackView(views: [titleLabel, pathLabel, indicator, countLabel, cancelButton])
		stack.orientation = .vertical
		stack.alignment = .leading
		stack.spacing = 8
		stack.edgeInsets = NSEdgeInsets(top: 16, left: 20, bottom: 16, right: 20)
		stack.translatesAutoresizingMaskIntoConstraints = false
		let content: NSView = NSView()
		content.addSubview(stack)
		NSLayoutConstraint.activate([
			stack.topAnchor.constraint(equalTo: content.topAnchor),
			stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
			stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
			stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
			indicator.widthAnchor.constraint(equalToConstant: 440),
			pathLabel.widthAnchor.constraint(equalToConstant: 440),
		])
		window.contentView = content
	}

	func update(_ progress: TransferProgress) {
		pathLabel.stringValue = progress.currentPath
		indicator.isIndeterminate = false
		indicator.minValue = 0
		indicator.maxValue = Double(max(progress.totalBytes, 1))
		indicator.doubleValue = Double(progress.bytesDone)
		countLabel.stringValue = String(format: String(localized: "%1$d of %2$d files, %3$@ of %4$@", bundle: .localization), progress.filesDone, progress.totalFiles, byteFormatter.string(fromByteCount: progress.bytesDone), byteFormatter.string(fromByteCount: progress.totalBytes))
	}

	@objc private func cancel(_ sender: Any?) {
		countLabel.stringValue = String(localized: "Cancelling…", bundle: .localization)
		onCancel?()
	}
}
