import AdbCommanderCore
import AppKit

extension NSToolbarItem.Identifier {
	static let refresh: NSToolbarItem.Identifier = NSToolbarItem.Identifier("refresh")
	static let goToFolder: NSToolbarItem.Identifier = NSToolbarItem.Identifier("goToFolder")
	static let hiddenFiles: NSToolbarItem.Identifier = NSToolbarItem.Identifier("hiddenFiles")
}

@MainActor
final class MainWindowController: NSWindowController, NSToolbarDelegate, NSWindowDelegate {
	let session: AdbSession
	let localPanel: PanelViewController = PanelViewController(side: .local)
	let devicePanel: PanelViewController = PanelViewController(side: .device)
	let localRootControl: LocalRootControl = LocalRootControl()
	let deviceHeader: DevicePanelHeaderView = DevicePanelHeaderView()
	let contentView: NSView = NSView()
	let splitView: NSSplitView = NSSplitView()
	private(set) var activePanel: PanelViewController
	private var connectingSerial: String?
	var openSettings: (() -> Void)?

	var oppositePanel: PanelViewController {
		return activePanel === localPanel ? devicePanel : localPanel
	}

	init(session: AdbSession) {
		self.session = session
		self.activePanel = localPanel
		let window: NSWindow = NSWindow(
			contentRect: NSRect(x: 0, y: 0, width: 1200, height: 750),
			styleMask: [.titled, .closable, .miniaturizable, .resizable],
			backing: .buffered,
			defer: false
		)
		window.title = "ADB Commander"
		window.minSize = NSSize(width: 800, height: 500)
		window.setFrameAutosaveName("MainWindow")
		super.init(window: window)
		window.delegate = self
		buildContent()
		buildToolbar()
		wirePanels()
		session.addObserver { [weak self] () -> Void in
			self?.sessionDidChange()
		}
	}

	@available(*, unavailable)
	required init?(coder: NSCoder) {
		fatalError("init(coder:) is not supported")
	}

	func start() {
		Task {
			await localPanel.setTree(provider: LocalFileSystemProvider(), rootPath: initialLocalRoot(), deviceSerial: nil)
			localRootControl.setRoot(localPanel.panelRootPath)
		}
		devicePanel.clearTree(message: String(localized: "Looking for adb…"))
		equalizePanels()
		activate(localPanel)
		window?.makeFirstResponder(localPanel.outlineView)
	}

	func activate(_ panel: PanelViewController) {
		activePanel = panel
		localPanel.isActive = panel === localPanel
		devicePanel.isActive = panel === devicePanel
		activePanelDidChange()
	}

	func activePanelDidChange() {
		updateToolbarState()
	}

	func switchPanel() {
		let next: PanelViewController = oppositePanel
		window?.makeFirstResponder(next.outlineView)
		activate(next)
		if next.outlineView.selectedRow < 0 && next.outlineView.numberOfRows > 0 {
			next.outlineView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
		}
	}

	@objc func refresh(_ sender: Any?) {
		Task {
			await activePanel.refreshAll()
		}
	}

	@objc func toggleHiddenFiles(_ sender: Any?) {
		activePanel.toggleHiddenFiles()
		updateToolbarState()
	}

	@objc func goToFolder(_ sender: Any?) {
		guard let window: NSWindow = window, activePanel.isOperational else {
			return
		}
		let alert: NSAlert = NSAlert()
		alert.messageText = String(localized: "Go to Folder")
		alert.informativeText = activePanel.side == .device ? String(localized: "Enter a path on the phone, e.g. /sdcard/DCIM") : String(localized: "Enter a path on the Mac, e.g. ~/Downloads")
		alert.addButton(withTitle: String(localized: "Go"))
		alert.addButton(withTitle: String(localized: "Cancel"))
		let field: NSTextField = NSTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
		field.stringValue = activePanel.selectedItem.map { (item: FileItem) -> String in item.isDirectoryLike ? item.path : RemotePath.parent(item.path) } ?? activePanel.panelRootPath
		alert.accessoryView = field
		alert.window.initialFirstResponder = field
		let panel: PanelViewController = activePanel
		alert.beginSheetModal(for: window) { [weak self] (response: NSApplication.ModalResponse) -> Void in
			guard response == .alertFirstButtonReturn else {
				return
			}
			let typed: String = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
			let path: String = panel.side == .local ? (typed as NSString).expandingTildeInPath : typed
			Task { @MainActor in
				do {
					try await panel.goToFolder(path)
					if panel.side == .local {
						self?.localRootControl.setRoot(panel.panelRootPath)
					}
				} catch {
					self?.showErrorAlert(error)
				}
			}
		}
	}

	func showErrorAlert(_ error: Error) {
		guard let window: NSWindow = window else {
			return
		}
		let alert: NSAlert = NSAlert()
		alert.alertStyle = .warning
		alert.messageText = Messages.text(for: error)
		alert.beginSheetModal(for: window)
	}

	private func initialLocalRoot() -> String {
		let saved: String = AppSettings.localRootPath
		var isDirectory: ObjCBool = false
		if FileManager.default.fileExists(atPath: saved, isDirectory: &isDirectory) && isDirectory.boolValue {
			return saved
		}
		return NSHomeDirectory()
	}

	private func buildContent() {
		splitView.isVertical = true
		splitView.dividerStyle = .thin
		splitView.translatesAutoresizingMaskIntoConstraints = false
		splitView.addArrangedSubview(localPanel.view)
		splitView.addArrangedSubview(devicePanel.view)
		localPanel.setHeader(localRootControl)
		devicePanel.setHeader(deviceHeader)
		contentView.addSubview(splitView)
		NSLayoutConstraint.activate([
			splitView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 6),
			splitView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 6),
			splitView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -6),
			splitView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -6),
		])
		window?.contentView = contentView
	}

	func equalizePanels() {
		splitView.layoutSubtreeIfNeeded()
		splitView.setPosition(splitView.bounds.width / 2, ofDividerAt: 0)
	}

	private func buildToolbar() {
		let toolbar: NSToolbar = NSToolbar(identifier: "MainToolbar")
		toolbar.delegate = self
		toolbar.displayMode = .iconAndLabel
		toolbar.allowsUserCustomization = false
		window?.toolbar = toolbar
		window?.toolbarStyle = .unified
	}

	private func wirePanels() {
		for panel: PanelViewController in [localPanel, devicePanel] {
			panel.onActivate = { [weak self] (activated: PanelViewController) -> Void in
				self?.activate(activated)
			}
			panel.onTab = { [weak self] () -> Void in
				self?.switchPanel()
			}
		}
		localRootControl.onChooseRoot = { [weak self] (path: String) -> Void in
			guard let self: MainWindowController = self else {
				return
			}
			Task { @MainActor in
				do {
					try await self.localPanel.changeLocalRoot(to: path)
				} catch {
					self.showErrorAlert(error)
				}
				self.localRootControl.setRoot(self.localPanel.panelRootPath)
			}
		}
		deviceHeader.onSelectDevice = { [weak self] (serial: String) -> Void in
			self?.session.selectDevice(serial: serial)
		}
		deviceHeader.onChooseAdb = { [weak self] () -> Void in
			self?.openSettings?()
		}
		deviceHeader.onRestartServer = { [weak self] () -> Void in
			self?.confirmRestartServer()
		}
	}

	private func confirmRestartServer() {
		guard let window: NSWindow = window else {
			return
		}
		let alert: NSAlert = NSAlert()
		alert.alertStyle = .warning
		alert.messageText = String(localized: "Restart the adb server?")
		alert.informativeText = String(localized: "This stops the running adb server. Other tools using it (Android Studio, scrcpy) will lose their connection.")
		alert.addButton(withTitle: String(localized: "Restart"))
		alert.addButton(withTitle: String(localized: "Cancel"))
		alert.beginSheetModal(for: window) { [weak self] (response: NSApplication.ModalResponse) -> Void in
			guard response == .alertFirstButtonReturn else {
				return
			}
			Task { @MainActor in
				do {
					try await self?.session.restartServer()
				} catch {
					self?.showErrorAlert(error)
				}
			}
		}
	}

	private func sessionDidChange() {
		let snapshot: DeviceSnapshot = session.snapshot
		deviceHeader.update(snapshot: snapshot)
		switch snapshot.state {
		case .ready(let device):
			guard let client: AdbClient = session.client else {
				return
			}
			if devicePanel.deviceSerial == device.serial && devicePanel.isOperational || connectingSerial == device.serial {
				return
			}
			connectingSerial = device.serial
			Task { @MainActor in
				await devicePanel.setTree(provider: AdbFileSystemProvider(client: client, serial: device.serial), rootPath: "/", deviceSerial: device.serial)
				await devicePanel.revealAndSelect(TargetResolver.defaultDeviceDirectory)
				connectingSerial = nil
				activePanelDidChange()
			}
		case .noDevice:
			disconnectDevicePanel(message: String(localized: "Connect the phone with a USB cable and enable USB debugging (Settings → Developer options)."))
		case .unauthorized:
			disconnectDevicePanel(message: String(localized: "Unlock the phone and accept the USB debugging prompt."))
		case .offline:
			disconnectDevicePanel(message: String(localized: "Reconnect the USB cable."))
		case .adbConflict(let serverProtocolVersion, let clientVersion):
			let available: String = session.candidates.map { (candidate: AdbCandidate) -> String in "\(candidate.path) (\(candidate.version.release), protocol \(candidate.version.protocolVersion))" }.joined(separator: "\n")
			let format: String = String(localized: "An adb server of another version is running (server protocol %1$d, this adb: protocol %2$d). It was probably started by another tool.\n\nAvailable adb:\n%3$@")
			disconnectDevicePanel(message: String(format: format, serverProtocolVersion, clientVersion.protocolVersion, available))
		case .error(let message):
			disconnectDevicePanel(message: message)
		}
	}

	private func disconnectDevicePanel(message: String) {
		connectingSerial = nil
		devicePanel.clearTree(message: message)
		activePanelDidChange()
	}

	func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
		return [.refresh, .goToFolder, .hiddenFiles, .flexibleSpace]
	}

	func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
		return [.refresh, .goToFolder, .hiddenFiles, .flexibleSpace]
	}

	func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
		let item: NSToolbarItem = NSToolbarItem(itemIdentifier: itemIdentifier)
		item.target = self
		switch itemIdentifier {
		case .refresh:
			item.label = String(localized: "Refresh")
			item.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: item.label)
			item.action = #selector(refresh(_:))
		case .goToFolder:
			item.label = String(localized: "Go to Folder")
			item.image = NSImage(systemSymbolName: "arrow.right.circle", accessibilityDescription: item.label)
			item.action = #selector(goToFolder(_:))
		case .hiddenFiles:
			item.label = String(localized: "Hidden Files")
			item.image = NSImage(systemSymbolName: "eye", accessibilityDescription: item.label)
			item.action = #selector(toggleHiddenFiles(_:))
		default:
			return nil
		}
		return item
	}

	private func updateToolbarState() {
		guard let items: [NSToolbarItem] = window?.toolbar?.items else {
			return
		}
		for item: NSToolbarItem in items where item.itemIdentifier == .hiddenFiles {
			item.image = NSImage(systemSymbolName: activePanel.showsHiddenFiles ? "eye.fill" : "eye", accessibilityDescription: item.label)
		}
	}
}
