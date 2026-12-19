import AdbCommanderCore
import AppKit
import Quartz
import UniformTypeIdentifiers

@MainActor
final class FileOpener {
	enum Mode {
		case defaultApplication
		case textEditor
		case quickLook
	}

	private struct Entry {
		let serial: String
		let sync: RemoteEditSync
	}

	static let confirmationThreshold: Int = 10
	static let syncInterval: TimeInterval = 1.0
	private static let cacheOwnerName: String = "pl.graff.ADBCommander"

	private unowned let windowController: MainWindowController
	private let cache: RemoteFileCache
	private var entries: [String: Entry] = [:]
	private var syncTimer: Timer?
	private var isSyncing: Bool = false
	let previewSource: PreviewItemsSource = PreviewItemsSource()

	init(windowController: MainWindowController) {
		self.windowController = windowController
		let base: String = FileOpener.cacheBaseDirectory()
		let pid: Int32 = ProcessInfo.processInfo.processIdentifier
		_ = try? RemoteFileCache.removeStaleSessions(in: base, currentProcess: pid) { (candidate: Int32) -> Bool in
			return kill(candidate, 0) == 0 || errno == EPERM
		}
		cache = RemoteFileCache.session(baseDirectory: base, processIdentifier: pid)
	}

	private var window: NSWindow? {
		return windowController.window
	}

	func canOpen(in panel: PanelViewController) -> Bool {
		guard panel.isOperational, !OpenActionResolver.openableFiles(panel.selectedItems).isEmpty else {
			return false
		}
		if panel.side == .device {
			return panel.deviceSerial != nil && windowController.session.client != nil
		}
		return true
	}

	func open(_ items: [FileItem], in panel: PanelViewController, mode: Mode) {
		let files: [FileItem] = OpenActionResolver.openableFiles(items)
		guard !files.isEmpty, let window: NSWindow = window else {
			return
		}
		Task { @MainActor in
			if files.count > FileOpener.confirmationThreshold {
				let confirmed: Bool = await Sheets.confirm(on: window, message: String(format: String(localized: "Open %d files?", bundle: .localization), files.count), detail: "", confirmTitle: String(localized: "Open", bundle: .localization))
				guard confirmed else {
					return
				}
			}
			let urls: [URL]
			if panel.side == .device {
				guard let downloaded: [URL] = await downloadCopies(of: files, from: panel, announcesSync: mode != .quickLook, window: window) else {
					return
				}
				urls = downloaded
			} else {
				urls = files.map { (item: FileItem) -> URL in URL(filePath: item.path) }
			}
			await launch(urls, mode: mode, window: window)
		}
	}

	func removeCache() {
		syncTimer?.invalidate()
		syncTimer = nil
		try? cache.removeAll()
	}

	private func downloadCopies(of files: [FileItem], from panel: PanelViewController, announcesSync: Bool, window: NSWindow) async -> [URL]? {
		guard let serial: String = panel.deviceSerial, let deviceProvider: any FileSystemProvider = panel.provider, let transferrer: AdbFileTransferrer = windowController.operations.makeDeviceTransferrer() else {
			return nil
		}
		let totalBytes: Int64 = files.reduce(0) { (sum: Int64, item: FileItem) -> Int64 in sum + item.size }
		let progressSheet: ProgressSheet = ProgressSheet(title: String(localized: "Downloading from the phone…", bundle: .localization))
		window.beginSheet(progressSheet.window, completionHandler: nil)
		let cache: RemoteFileCache = cache
		let existing: [String: RemoteEditSync] = entries.filter { (key: String, entry: Entry) -> Bool in entry.serial == serial }.mapValues(\.sync)
		let downloadTask: Task<[RemoteEditSync], Error> = Task { @MainActor in
			var syncs: [RemoteEditSync] = []
			var bytesDone: Int64 = 0
			for (index, item): (Int, FileItem) in files.enumerated() {
				try Task.checkCancellation()
				progressSheet.update(TransferProgress(currentPath: item.path, filesDone: index, totalFiles: files.count, bytesDone: bytesDone, totalBytes: totalBytes))
				let key: String = FileOpener.key(serial: serial, remotePath: item.path)
				if let sync: RemoteEditSync = existing[key] {
					_ = try await sync.reopen()
					syncs.append(sync)
				} else {
					let localPath: String = try cache.prepareLocalPath(serial: serial, remotePath: item.path)
					let sync: RemoteEditSync = RemoteEditSync(remotePath: item.path, localPath: localPath, localProvider: LocalFileSystemProvider(), deviceProvider: deviceProvider, transferrer: transferrer)
					do {
						try await sync.download()
					} catch {
						try? FileManager.default.removeItem(atPath: localPath)
						throw error
					}
					entries[key] = Entry(serial: serial, sync: sync)
					syncs.append(sync)
				}
				bytesDone += item.size
			}
			return syncs
		}
		progressSheet.onCancel = { () -> Void in
			downloadTask.cancel()
		}
		let result: Result<[RemoteEditSync], Error> = await downloadTask.result
		window.endSheet(progressSheet.window)
		startSyncTimerIfNeeded()
		switch result {
		case .success(let syncs):
			let names: String = files.map(\.name).joined(separator: ", ")
			if announcesSync {
				windowController.showStatus(String(format: String(localized: "Opened from the phone: %@. Saved changes are sent back to the phone.", bundle: .localization), names))
			}
			return syncs.map { (sync: RemoteEditSync) -> URL in URL(filePath: sync.localPath) }
		case .failure(let error):
			if !(error is CancellationError) {
				await Sheets.showError(on: window, error: error)
			}
			return nil
		}
	}

	private func launch(_ urls: [URL], mode: Mode, window: NSWindow) async {
		switch mode {
		case .quickLook:
			showQuickLook(urls)
		case .defaultApplication:
			for url: URL in urls {
				do {
					_ = try await NSWorkspace.shared.open(url, configuration: NSWorkspace.OpenConfiguration())
				} catch {
					await Sheets.showError(on: window, error: error)
					return
				}
			}
		case .textEditor:
			guard let editor: URL = NSWorkspace.shared.urlForApplication(toOpen: UTType.plainText) else {
				return
			}
			do {
				_ = try await NSWorkspace.shared.open(urls, withApplicationAt: editor, configuration: NSWorkspace.OpenConfiguration())
			} catch {
				await Sheets.showError(on: window, error: error)
			}
		}
	}

	private func showQuickLook(_ urls: [URL]) {
		previewSource.urls = urls
		guard let panel: QLPreviewPanel = QLPreviewPanel.shared() else {
			return
		}
		if panel.isVisible {
			panel.reloadData()
			panel.currentPreviewItemIndex = 0
		} else {
			panel.makeKeyAndOrderFront(nil)
		}
	}

	private func startSyncTimerIfNeeded() {
		guard syncTimer == nil, !entries.isEmpty else {
			return
		}
		syncTimer = Timer.scheduledTimer(withTimeInterval: FileOpener.syncInterval, repeats: true) { [weak self] (_: Timer) -> Void in
			MainActor.assumeIsolated {
				self?.syncChangedFiles()
			}
		}
	}

	private func syncChangedFiles() {
		guard !isSyncing, let window: NSWindow = window else {
			return
		}
		isSyncing = true
		let snapshot: [Entry] = Array(entries.values)
		Task { @MainActor in
			for entry: Entry in snapshot {
				await syncEntry(entry, window: window)
			}
			isSyncing = false
		}
	}

	private func syncEntry(_ entry: Entry, window: NSWindow) async {
		let name: String = RemotePath.lastComponent(entry.sync.remotePath)
		do {
			let outcome: RemoteSyncOutcome = try await entry.sync.syncIfChanged { @MainActor (conflict: RemoteEditConflict) async -> RemoteEditConflictChoice in
				return await FileOpener.askConflict(conflict, remotePath: entry.sync.remotePath, on: window)
			}
			switch outcome {
			case .uploaded:
				windowController.showStatus(String(format: String(localized: "Sent to the phone: %@", bundle: .localization), name))
				if windowController.devicePanel.deviceSerial == entry.serial {
					await windowController.devicePanel.refreshAfterChange(in: RemotePath.parent(entry.sync.remotePath))
				}
			case .keptRemote:
				windowController.showStatus(String(format: String(localized: "Not sent to the phone: %@", bundle: .localization), name))
			case .unchanged, .pending:
				break
			}
		} catch {
			windowController.showStatus(String(format: String(localized: "Could not send to the phone: %@", bundle: .localization), name))
			let alert: NSAlert = NSAlert()
			alert.alertStyle = .warning
			alert.messageText = String(format: String(localized: "Could not send “%@” to the phone.", bundle: .localization), name)
			alert.informativeText = Messages.text(for: error) + "\n\n" + String(localized: "Save the file again to retry.", bundle: .localization)
			_ = await Sheets.present(alert, on: window)
		}
	}

	private static func askConflict(_ conflict: RemoteEditConflict, remotePath: String, on window: NSWindow) async -> RemoteEditConflictChoice {
		let alert: NSAlert = NSAlert()
		alert.alertStyle = .warning
		let name: String = RemotePath.lastComponent(remotePath)
		switch conflict {
		case .remoteModified:
			alert.messageText = String(format: String(localized: "“%@” was changed on the phone after it was opened.", bundle: .localization), name)
			alert.informativeText = String(localized: "Sending your version replaces the file on the phone.", bundle: .localization)
		case .remoteDeleted:
			alert.messageText = String(format: String(localized: "“%@” was deleted from the phone after it was opened.", bundle: .localization), name)
			alert.informativeText = String(localized: "Sending your version creates the file on the phone again.", bundle: .localization)
		}
		alert.addButton(withTitle: String(localized: "Send to Phone", bundle: .localization))
		alert.addButton(withTitle: String(localized: "Don’t Send", bundle: .localization))
		return await Sheets.present(alert, on: window) == .alertFirstButtonReturn ? .upload : .keepRemote
	}

	private static func key(serial: String, remotePath: String) -> String {
		return serial + "\u{0}" + remotePath
	}

	private static func cacheBaseDirectory() -> String {
		let caches: URL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
		return caches.appending(path: Bundle.main.bundleIdentifier ?? cacheOwnerName).appending(path: "RemoteFiles").path(percentEncoded: false)
	}
}

@MainActor
final class PreviewItemsSource: NSObject, @preconcurrency QLPreviewPanelDataSource {
	var urls: [URL] = []

	func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
		return urls.count
	}

	func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
		return urls[index] as NSURL
	}
}
