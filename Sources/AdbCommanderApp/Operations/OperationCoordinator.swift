import AdbCommanderCore
import AppKit

@MainActor
final class OperationCoordinator {
	private unowned let windowController: MainWindowController
	private(set) var isBusy: Bool = false

	init(windowController: MainWindowController) {
		self.windowController = windowController
	}

	private var window: NSWindow? {
		return windowController.window
	}

	var canTransfer: Bool {
		return !isBusy && windowController.localPanel.isOperational && windowController.devicePanel.isOperational && !windowController.activePanel.selectedItems.isEmpty
	}

	var canCreateFolder: Bool {
		return !isBusy && windowController.activePanel.isOperational
	}

	var canModifySelection: Bool {
		return !isBusy && windowController.activePanel.isOperational && !windowController.activePanel.selectedItems.isEmpty
	}

	var canRename: Bool {
		return canModifySelection && windowController.activePanel.selectedItems.count == 1
	}

	func copy() {
		startTransferFromSelection(kind: .copy)
	}

	func move() {
		startTransferFromSelection(kind: .move)
	}

	func rename() {
		guard canRename else {
			return
		}
		windowController.activePanel.beginRename()
	}

	func newFolder() {
		guard canCreateFolder, let window: NSWindow = window else {
			return
		}
		let panel: PanelViewController = windowController.activePanel
		guard let provider: any FileSystemProvider = panel.provider else {
			return
		}
		let targetDirectory: String = TargetResolver.targetDirectory(selected: panel.selectedItem, side: panel.side, panelRootPath: panel.panelRootPath)
		Task { @MainActor in
			guard let name: String = await Sheets.askName(on: window, message: String(localized: "New Folder"), defaultName: String(localized: "untitled folder"), confirmTitle: String(localized: "Create")) else {
				return
			}
			let path: String = RemotePath.join(targetDirectory, name)
			do {
				try await provider.createDirectory(path)
				await panel.refreshAfterChange(in: targetDirectory)
				await panel.revealAndSelect(path)
			} catch {
				await Sheets.showError(on: window, error: error)
			}
		}
	}

	func delete() {
		guard canModifySelection, let window: NSWindow = window else {
			return
		}
		let panel: PanelViewController = windowController.activePanel
		guard let provider: any FileSystemProvider = panel.provider else {
			return
		}
		let items: [FileItem] = SelectionNormalizer.normalize(panel.selectedItems)
		let folders: Int = items.filter(\.isDirectoryLike).count
		let files: Int = items.count - folders
		let detail: String = String(format: String(localized: "%1$d files and %2$d folders"), files, folders)
		Task { @MainActor in
			let confirmed: Bool
			if panel.side == .device {
				confirmed = await Sheets.confirm(on: window, message: String(format: String(localized: "Permanently delete %d items from the phone? This cannot be undone."), items.count), detail: detail, confirmTitle: String(localized: "Delete"), style: .critical)
			} else {
				confirmed = await Sheets.confirm(on: window, message: String(format: String(localized: "Move %d items to the Trash?"), items.count), detail: detail, confirmTitle: String(localized: "Move to Trash"))
			}
			guard confirmed else {
				return
			}
			isBusy = true
			windowController.operationStateDidChange()
			var failures: [TransferFailure] = []
			for item: FileItem in items {
				do {
					try await provider.delete([item.path])
				} catch let error as FileSystemError {
					failures.append(TransferFailure(path: item.path, error: error))
				} catch {
					failures.append(TransferFailure(path: item.path, error: .commandFailed(message: error.localizedDescription)))
				}
			}
			let parents: Set<String> = Set(items.map { (item: FileItem) -> String in RemotePath.parent(item.path) })
			for parent: String in parents {
				await panel.refreshAfterChange(in: parent)
			}
			isBusy = false
			windowController.operationStateDidChange()
			if !failures.isEmpty {
				await Sheets.showReport(on: window, report: TransferReport(completedFiles: items.count - failures.count, skippedPaths: [], failures: failures, deletedSources: [], wasCancelled: false))
			}
		}
	}

	func performRename(in panel: PanelViewController, item: FileItem, newName: String) {
		guard let provider: any FileSystemProvider = panel.provider, let window: NSWindow = window else {
			return
		}
		Task { @MainActor in
			do {
				try await provider.rename(item.path, to: newName)
				let parent: String = RemotePath.parent(item.path)
				await panel.refreshAfterChange(in: parent)
				await panel.revealAndSelect(RemotePath.join(parent, newName))
			} catch {
				await Sheets.showError(on: window, error: error)
			}
		}
	}

	func transfer(kind: TransferKind, from side: PanelSide, sources: [FileItem], targetDirectory: String) {
		guard !isBusy, let window: NSWindow = window, !sources.isEmpty else {
			return
		}
		guard let localProvider: any FileSystemProvider = windowController.localPanel.provider, let deviceProvider: any FileSystemProvider = windowController.devicePanel.provider, let client: AdbClient = windowController.session.client, let serial: String = windowController.devicePanel.deviceSerial else {
			return
		}
		let serverGuard: AdbServerGuard? = windowController.session.activeVersion.map { (version: AdbVersion) -> AdbServerGuard in AdbServerGuard(probe: AdbServerProbe(), expectedProtocolVersion: version.protocolVersion) }
		let service: TransferService = TransferService(localProvider: localProvider, deviceProvider: deviceProvider, transferrer: AdbFileTransferrer(client: client, serial: serial, serverGuard: serverGuard))
		let request: TransferRequest = TransferRequest(kind: kind, from: side, sources: SelectionNormalizer.normalize(sources), targetDirectory: targetDirectory)
		let sourcePanel: PanelViewController = side == .local ? windowController.localPanel : windowController.devicePanel
		let targetPanel: PanelViewController = side == .local ? windowController.devicePanel : windowController.localPanel
		Task { @MainActor in
			let count: Int = request.sources.count
			let message: String
			let confirmTitle: String
			switch kind {
			case .copy:
				message = String(format: String(localized: "Copy %d items to:"), count)
				confirmTitle = String(localized: "Copy")
			case .move:
				message = String(format: String(localized: "Move %d items to:"), count)
				confirmTitle = String(localized: "Move")
			}
			guard await Sheets.confirm(on: window, message: message, detail: targetDirectory, confirmTitle: confirmTitle) else {
				return
			}
			isBusy = true
			windowController.operationStateDidChange()
			let progressSheet: ProgressSheet = ProgressSheet(title: kind == .copy ? String(localized: "Copying…") : String(localized: "Moving…"))
			window.beginSheet(progressSheet.window, completionHandler: nil)
			let sheetWindow: NSWindow = progressSheet.window
			let runTask: Task<TransferReport, Never> = Task { @MainActor in
				await service.run(
					request,
					askConflict: { (conflict: Conflict) async -> ConflictChoice in
						await Sheets.askConflict(on: sheetWindow, conflict: conflict)
					},
					onProgress: { (progress: TransferProgress) -> Void in
						Task { @MainActor in
							progressSheet.update(progress)
						}
					}
				)
			}
			progressSheet.onCancel = { () -> Void in
				runTask.cancel()
			}
			let report: TransferReport = await runTask.value
			window.endSheet(sheetWindow)
			await targetPanel.refreshAfterChange(in: targetDirectory)
			if kind == .move {
				let parents: Set<String> = Set(request.sources.map { (item: FileItem) -> String in RemotePath.parent(item.path) })
				for parent: String in parents {
					await sourcePanel.refreshAfterChange(in: parent)
				}
			}
			isBusy = false
			windowController.operationStateDidChange()
			await Sheets.showReport(on: window, report: report)
		}
	}

	func transferDropped(kind: TransferKind, from side: PanelSide, paths: [String], targetDirectory: String) {
		let sourcePanel: PanelViewController = side == .local ? windowController.localPanel : windowController.devicePanel
		let provider: any FileSystemProvider = sourcePanel.provider ?? LocalFileSystemProvider()
		Task { @MainActor in
			var items: [FileItem] = []
			for path: String in paths {
				if let item: FileItem = try? await provider.itemInfo(path) {
					items.append(item)
				}
			}
			transfer(kind: kind, from: side, sources: items, targetDirectory: targetDirectory)
		}
	}

	private func startTransferFromSelection(kind: TransferKind) {
		guard canTransfer else {
			return
		}
		let source: PanelViewController = windowController.activePanel
		let target: PanelViewController = windowController.oppositePanel
		let targetDirectory: String = TargetResolver.targetDirectory(selected: target.selectedItem, side: target.side, panelRootPath: target.panelRootPath)
		transfer(kind: kind, from: source.side, sources: source.selectedItems, targetDirectory: targetDirectory)
	}
}
