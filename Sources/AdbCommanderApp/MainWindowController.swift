import AdbCommanderCore
import AppKit
import Quartz

extension NSToolbarItem.Identifier {
	static let refresh: NSToolbarItem.Identifier = NSToolbarItem.Identifier("refresh")
	static let goToFolder: NSToolbarItem.Identifier = NSToolbarItem.Identifier("goToFolder")
	static let hiddenFiles: NSToolbarItem.Identifier = NSToolbarItem.Identifier("hiddenFiles")
}

@MainActor
final class MainWindowController: NSWindowController, NSToolbarDelegate, NSWindowDelegate, NSMenuItemValidation {
	let session: AdbSession
	let localPanel: PanelViewController = PanelViewController(side: .local)
	let devicePanel: PanelViewController = PanelViewController(side: .device)
	let localRootControl: LocalRootControl = LocalRootControl()
	let deviceHeader: DevicePanelHeaderView = DevicePanelHeaderView()
	let contentView: NSView = NSView()
	let splitView: NSSplitView = NSSplitView()
	let buttonBar: ButtonBarView = ButtonBarView()
	private(set) var operations: OperationCoordinator!
	private(set) var opener: FileOpener!
	private var statusGeneration: Int = 0
	private var keyMonitor: Any?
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
		operations = OperationCoordinator(windowController: self)
		opener = FileOpener(windowController: self)
		buildContent()
		buildToolbar()
		wirePanels()
		wireButtonBar()
		installKeyMonitor()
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
		devicePanel.clearTree(message: String(localized: "Looking for adb…", bundle: .localization))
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
		operationStateDidChange()
	}

	func operationStateDidChange() {
		let canOpen: Bool = opener.canOpen(in: activePanel)
		buttonBar.viewButton.isEnabled = canOpen
		buttonBar.editButton.isEnabled = canOpen
		buttonBar.copyButton.isEnabled = operations.canTransfer
		buttonBar.moveButton.isEnabled = operations.canTransfer
		buttonBar.newFolderButton.isEnabled = operations.canCreateFolder
		buttonBar.deleteButton.isEnabled = operations.canModifySelection
		buttonBar.renameButton.isEnabled = operations.canRename
		let count: Int = activePanel.selectedItems.count
		buttonBar.selectionLabel.stringValue = count > 0 ? String(format: String(localized: "%d selected", bundle: .localization), count) : ""
	}

	func showStatus(_ text: String) {
		statusGeneration += 1
		let generation: Int = statusGeneration
		buttonBar.statusLabel.stringValue = text
		buttonBar.statusLabel.toolTip = text
		Task { @MainActor [weak self] in
			try? await Task.sleep(for: .seconds(8))
			guard let self: MainWindowController = self, self.statusGeneration == generation else {
				return
			}
			self.buttonBar.statusLabel.stringValue = ""
			self.buttonBar.statusLabel.toolTip = nil
		}
	}

	func openSelection(in panel: PanelViewController, items: [FileItem]) {
		switch OpenActionResolver.resolve(items) {
		case .none:
			return
		case .toggleDirectory:
			panel.toggleSelectedDirectory()
		case .openFiles(let files):
			guard opener.canOpen(in: panel) || panel.side == .local else {
				return
			}
			opener.open(files, in: panel, mode: .defaultApplication)
		}
	}

	@objc func openItems(_ sender: Any?) {
		openSelection(in: activePanel, items: activePanel.selectedItems)
	}

	@objc func viewItems(_ sender: Any?) {
		guard opener.canOpen(in: activePanel) else {
			return
		}
		opener.open(activePanel.selectedItems, in: activePanel, mode: .quickLook)
	}

	@objc func editItems(_ sender: Any?) {
		guard opener.canOpen(in: activePanel) else {
			return
		}
		opener.open(activePanel.selectedItems, in: activePanel, mode: .textEditor)
	}

	override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool {
		return true
	}

	override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
		MainActor.assumeIsolated {
			panel.dataSource = opener.previewSource
		}
	}

	override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {
		MainActor.assumeIsolated {
			panel.dataSource = nil
		}
	}

	@objc func copyItems(_ sender: Any?) {
		operations.copy()
	}

	@objc func moveItems(_ sender: Any?) {
		operations.move()
	}

	@objc func newFolder(_ sender: Any?) {
		operations.newFolder()
	}

	@objc func deleteItems(_ sender: Any?) {
		operations.delete()
	}

	@objc func renameItem(_ sender: Any?) {
		operations.rename()
	}

	func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
		switch menuItem.action {
		case #selector(openItems(_:)):
			return activePanel.isOperational && OpenActionResolver.resolve(activePanel.selectedItems) != .none
		case #selector(viewItems(_:)), #selector(editItems(_:)):
			return opener.canOpen(in: activePanel)
		case #selector(copyItems(_:)), #selector(moveItems(_:)):
			return operations.canTransfer
		case #selector(newFolder(_:)):
			return operations.canCreateFolder
		case #selector(deleteItems(_:)):
			return operations.canModifySelection
		case #selector(renameItem(_:)):
			return operations.canRename
		case #selector(goToFolder(_:)), #selector(refresh(_:)), #selector(toggleHiddenFiles(_:)):
			if menuItem.action == #selector(toggleHiddenFiles(_:)) {
				menuItem.state = activePanel.showsHiddenFiles ? .on : .off
			}
			return activePanel.isOperational
		default:
			return true
		}
	}

	private func wireButtonBar() {
		let pairs: [(NSButton, Selector)] = [
			(buttonBar.viewButton, #selector(viewItems(_:))),
			(buttonBar.editButton, #selector(editItems(_:))),
			(buttonBar.copyButton, #selector(copyItems(_:))),
			(buttonBar.moveButton, #selector(moveItems(_:))),
			(buttonBar.newFolderButton, #selector(newFolder(_:))),
			(buttonBar.deleteButton, #selector(deleteItems(_:))),
			(buttonBar.renameButton, #selector(renameItem(_:))),
		]
		for (button, action): (NSButton, Selector) in pairs {
			button.target = self
			button.action = action
		}
	}

	private func installKeyMonitor() {
		keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] (event: NSEvent) -> NSEvent? in
			guard let self: MainWindowController = self, let window: NSWindow = self.window else {
				return event
			}
			guard event.window === window, window.isKeyWindow, window.attachedSheet == nil, !(window.firstResponder is NSText) else {
				return event
			}
			let modifiers: NSEvent.ModifierFlags = event.modifierFlags.intersection([.command, .option, .control, .shift])
			switch (event.specialKey, modifiers) {
			case (.some(.f3), []):
				self.viewItems(nil)
			case (.some(.f4), []):
				self.editItems(nil)
			case (.some(.f5), []):
				self.operations.copy()
			case (.some(.f6), []):
				self.operations.move()
			case (.some(.f6), [.shift]):
				self.operations.rename()
			case (.some(.f7), []):
				self.operations.newFolder()
			case (.some(.f8), []):
				self.operations.delete()
			default:
				return event
			}
			return nil
		}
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
		alert.messageText = String(localized: "Go to Folder", bundle: .localization)
		alert.informativeText = activePanel.side == .device ? String(localized: "Enter a path on the phone, e.g. /sdcard/DCIM", bundle: .localization) : String(localized: "Enter a path on the Mac, e.g. ~/Downloads", bundle: .localization)
		alert.addButton(withTitle: String(localized: "Go", bundle: .localization))
		alert.addButton(withTitle: String(localized: "Cancel", bundle: .localization))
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
		buttonBar.translatesAutoresizingMaskIntoConstraints = false
		contentView.addSubview(splitView)
		contentView.addSubview(buttonBar)
		NSLayoutConstraint.activate([
			splitView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 6),
			splitView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 6),
			splitView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -6),
			buttonBar.topAnchor.constraint(equalTo: splitView.bottomAnchor, constant: 8),
			buttonBar.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 10),
			buttonBar.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -10),
			buttonBar.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10),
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
			panel.onSelectionChange = { [weak self] () -> Void in
				self?.operationStateDidChange()
			}
			panel.onDrop = { [weak self] (side: PanelSide, paths: [String], targetDirectory: String, kind: TransferKind) -> Void in
				self?.operations.transferDropped(kind: kind, from: side, paths: paths, targetDirectory: targetDirectory)
			}
			panel.onRenameRequest = { [weak self, unowned panel] (item: FileItem, newName: String) -> Void in
				self?.operations.performRename(in: panel, item: item, newName: newName)
			}
			panel.onOpenRequest = { [weak self, unowned panel] (items: [FileItem]) -> Void in
				self?.openSelection(in: panel, items: items)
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
		alert.messageText = String(localized: "Restart the adb server?", bundle: .localization)
		alert.informativeText = String(localized: "This stops the running adb server. Other tools using it (Android Studio, scrcpy) will lose their connection.", bundle: .localization)
		alert.addButton(withTitle: String(localized: "Restart", bundle: .localization))
		alert.addButton(withTitle: String(localized: "Cancel", bundle: .localization))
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
			disconnectDevicePanel(message: String(localized: "Connect the phone with a USB cable and enable USB debugging (Settings → Developer options).", bundle: .localization))
		case .unauthorized:
			disconnectDevicePanel(message: String(localized: "Unlock the phone and accept the USB debugging prompt.", bundle: .localization))
		case .offline:
			disconnectDevicePanel(message: String(localized: "Reconnect the USB cable.", bundle: .localization))
		case .adbConflict(let serverProtocolVersion, let clientVersion):
			let available: String = session.candidates.map { (candidate: AdbCandidate) -> String in "\(candidate.path) (\(candidate.version.release), protocol \(candidate.version.protocolVersion))" }.joined(separator: "\n")
			let format: String = String(localized: "An adb server of another version is running (server protocol %1$d, this adb: protocol %2$d). It was probably started by another tool.\n\nAvailable adb:\n%3$@", bundle: .localization)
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
			item.label = String(localized: "Refresh", bundle: .localization)
			item.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: item.label)
			item.action = #selector(refresh(_:))
		case .goToFolder:
			item.label = String(localized: "Go to Folder", bundle: .localization)
			item.image = NSImage(systemSymbolName: "arrow.right.circle", accessibilityDescription: item.label)
			item.action = #selector(goToFolder(_:))
		case .hiddenFiles:
			item.label = String(localized: "Hidden Files", bundle: .localization)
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
