import AdbCommanderCore
import AppKit

@MainActor
final class PanelViewController: NSViewController, NSTextFieldDelegate {
	let side: PanelSide
	private(set) var treeModel: FileTreeModel?
	private(set) var provider: (any FileSystemProvider)?
	private(set) var deviceSerial: String?
	let outlineView: PanelOutlineView = PanelOutlineView()
	let dataSource: FileOutlineDataSource = FileOutlineDataSource()
	var onActivate: ((PanelViewController) -> Void)?
	var onTab: (() -> Void)?
	var onSelectionChange: (() -> Void)?
	var onRenameRequest: ((FileItem, String) -> Void)?
	var onOpenRequest: (([FileItem]) -> Void)?
	var onDrop: ((PanelSide, [String], String, TransferKind) -> Void)?
	private let headerContainer: NSView = NSView()
	private let pathLabel: NSTextField = NSTextField(labelWithString: "")
	private let messageLabel: NSTextField = NSTextField(wrappingLabelWithString: "")
	private let scrollView: NSScrollView = NSScrollView()
	private var renamingNode: FileTreeNode?

	var isActive: Bool = false {
		didSet {
			updateBorder()
		}
	}

	var isOperational: Bool {
		return treeModel != nil
	}

	var panelRootPath: String {
		return treeModel?.root.item.path ?? "/"
	}

	var selectedNodes: [FileTreeNode] {
		return outlineView.selectedRowIndexes.compactMap { (row: Int) -> FileTreeNode? in outlineView.item(atRow: row) as? FileTreeNode }
	}

	var selectedItems: [FileItem] {
		return selectedNodes.map(\.item)
	}

	var selectedItem: FileItem? {
		guard outlineView.selectedRow >= 0 else {
			return nil
		}
		return (outlineView.item(atRow: outlineView.selectedRow) as? FileTreeNode)?.item
	}

	init(side: PanelSide) {
		self.side = side
		super.init(nibName: nil, bundle: nil)
	}

	@available(*, unavailable)
	required init?(coder: NSCoder) {
		fatalError("init(coder:) is not supported")
	}

	override func loadView() {
		let container: NSView = NSView()
		container.wantsLayer = true
		container.layer?.cornerRadius = 6
		headerContainer.translatesAutoresizingMaskIntoConstraints = false
		pathLabel.translatesAutoresizingMaskIntoConstraints = false
		pathLabel.lineBreakMode = .byTruncatingMiddle
		pathLabel.textColor = .secondaryLabelColor
		pathLabel.font = .monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
		messageLabel.translatesAutoresizingMaskIntoConstraints = false
		messageLabel.alignment = .center
		messageLabel.textColor = .secondaryLabelColor
		messageLabel.isHidden = true
		configureOutline()
		scrollView.translatesAutoresizingMaskIntoConstraints = false
		scrollView.documentView = outlineView
		scrollView.hasVerticalScroller = true
		scrollView.hasHorizontalScroller = false
		scrollView.autohidesScrollers = true
		for subview: NSView in [headerContainer, pathLabel, scrollView, messageLabel] {
			container.addSubview(subview)
		}
		NSLayoutConstraint.activate([
			headerContainer.topAnchor.constraint(equalTo: container.topAnchor, constant: 6),
			headerContainer.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 6),
			headerContainer.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -6),
			headerContainer.heightAnchor.constraint(equalToConstant: 26),
			pathLabel.topAnchor.constraint(equalTo: headerContainer.bottomAnchor, constant: 4),
			pathLabel.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 8),
			pathLabel.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -8),
			scrollView.topAnchor.constraint(equalTo: pathLabel.bottomAnchor, constant: 4),
			scrollView.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 2),
			scrollView.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -2),
			scrollView.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -2),
			messageLabel.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor),
			messageLabel.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor, constant: 24),
			messageLabel.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor, constant: -24),
		])
		view = container
		updateBorder()
	}

	func setHeader(_ header: NSView) {
		header.translatesAutoresizingMaskIntoConstraints = false
		headerContainer.subviews.forEach { (subview: NSView) -> Void in subview.removeFromSuperview() }
		headerContainer.addSubview(header)
		NSLayoutConstraint.activate([
			header.topAnchor.constraint(equalTo: headerContainer.topAnchor),
			header.bottomAnchor.constraint(equalTo: headerContainer.bottomAnchor),
			header.leadingAnchor.constraint(equalTo: headerContainer.leadingAnchor),
			header.trailingAnchor.constraint(equalTo: headerContainer.trailingAnchor),
		])
	}

	func setTree(provider: any FileSystemProvider, rootPath: String, deviceSerial: String?) async {
		self.provider = provider
		self.deviceSerial = deviceSerial
		let model: FileTreeModel = FileTreeModel(provider: provider, rootPath: rootPath)
		model.showsHiddenFiles = treeModel?.showsHiddenFiles ?? false
		treeModel = model
		dataSource.model = model
		messageLabel.isHidden = true
		await model.loadChildren(of: model.root)
		if treeModel === model {
			outlineView.reloadData()
			if let error: FileSystemError = model.root.loadError {
				messageLabel.stringValue = Messages.text(for: error)
				messageLabel.isHidden = false
			}
			selectionDidChange()
		}
	}

	func clearTree(message: String) {
		treeModel = nil
		provider = nil
		deviceSerial = nil
		dataSource.model = nil
		outlineView.reloadData()
		messageLabel.stringValue = message
		messageLabel.isHidden = false
		selectionDidChange()
	}

	func refreshAfterChange(in directoryPath: String) async {
		guard let model: FileTreeModel = treeModel else {
			return
		}
		let node: FileTreeNode? = model.loadedNode(atPath: directoryPath)
		guard let target: FileTreeNode = node else {
			return
		}
		await model.refresh(target)
		guard treeModel === model else {
			return
		}
		reload(node: target)
	}

	func refreshAll() async {
		guard let model: FileTreeModel = treeModel else {
			return
		}
		let selectedPaths: Set<String> = Set(selectedItems.map(\.path))
		await model.refresh(model.root)
		guard treeModel === model else {
			return
		}
		outlineView.reloadData()
		restoreSelection(selectedPaths)
	}

	func goToFolder(_ path: String) async throws {
		guard let model: FileTreeModel = treeModel else {
			return
		}
		if side == .local && !RemotePath.isInside(path, base: model.root.item.path) {
			try await changeLocalRoot(to: path)
			return
		}
		let chain: [FileTreeNode] = try await model.reveal(path: path)
		guard treeModel === model else {
			return
		}
		select(chain: chain)
	}

	func revealAndSelect(_ path: String) async {
		guard let model: FileTreeModel = treeModel, let chain: [FileTreeNode] = try? await model.reveal(path: path), treeModel === model else {
			return
		}
		select(chain: chain)
	}

	func changeLocalRoot(to path: String) async throws {
		guard side == .local, let provider: any FileSystemProvider = provider else {
			return
		}
		guard let item: FileItem = try await provider.itemInfo(path), item.isDirectoryLike else {
			throw FileSystemError.notFound(path: path)
		}
		AppSettings.localRootPath = path
		await setTree(provider: provider, rootPath: path, deviceSerial: nil)
	}

	func toggleHiddenFiles() {
		guard let model: FileTreeModel = treeModel else {
			return
		}
		let selectedPaths: Set<String> = Set(selectedItems.map(\.path))
		model.showsHiddenFiles.toggle()
		outlineView.reloadData()
		restoreSelection(selectedPaths)
	}

	var showsHiddenFiles: Bool {
		return treeModel?.showsHiddenFiles ?? false
	}

	func beginRename() {
		guard outlineView.selectedRowIndexes.count == 1, let node: FileTreeNode = outlineView.item(atRow: outlineView.selectedRow) as? FileTreeNode else {
			return
		}
		guard let cell: NSTableCellView = outlineView.view(atColumn: 0, row: outlineView.selectedRow, makeIfNecessary: true) as? NSTableCellView, let textField: NSTextField = cell.textField else {
			return
		}
		renamingNode = node
		textField.isEditable = true
		textField.isSelectable = true
		textField.delegate = self
		view.window?.makeFirstResponder(textField)
		if let editor: NSText = textField.currentEditor() {
			let name: NSString = node.item.name as NSString
			let stemLength: Int = node.item.isDirectoryLike || name.pathExtension.isEmpty ? name.length : name.length - name.pathExtension.count - 1
			editor.selectedRange = NSRange(location: 0, length: stemLength)
		}
	}

	func controlTextDidEndEditing(_ notification: Notification) {
		guard let textField: NSTextField = notification.object as? NSTextField, let node: FileTreeNode = renamingNode else {
			return
		}
		renamingNode = nil
		textField.isEditable = false
		textField.isSelectable = false
		let newName: String = textField.stringValue
		textField.stringValue = node.item.name
		view.window?.makeFirstResponder(outlineView)
		let movement: Int = (notification.userInfo?["NSTextMovement"] as? Int) ?? NSTextMovement.other.rawValue
		if movement == NSTextMovement.cancel.rawValue || newName == node.item.name || newName.isEmpty {
			return
		}
		onRenameRequest?(node.item, newName)
	}

	func selectionDidChange() {
		if let item: FileItem = selectedItem {
			pathLabel.stringValue = item.path
		} else {
			pathLabel.stringValue = treeModel?.root.item.path ?? ""
		}
		onSelectionChange?()
	}

	private func configureOutline() {
		let columns: [(NSUserInterfaceItemIdentifier, String, CGFloat)] = side == .device
			? [(.nameColumn, String(localized: "Name", bundle: .localization), 260), (.sizeColumn, String(localized: "Size", bundle: .localization), 80), (.dateColumn, String(localized: "Date Modified", bundle: .localization), 130), (.permissionsColumn, String(localized: "Permissions", bundle: .localization), 90)]
			: [(.nameColumn, String(localized: "Name", bundle: .localization), 300), (.sizeColumn, String(localized: "Size", bundle: .localization), 80), (.dateColumn, String(localized: "Date Modified", bundle: .localization), 130)]
		for (identifier, title, width): (NSUserInterfaceItemIdentifier, String, CGFloat) in columns {
			let column: NSTableColumn = NSTableColumn(identifier: identifier)
			column.title = title
			column.width = width
			column.minWidth = 50
			outlineView.addTableColumn(column)
			if identifier == .nameColumn {
				outlineView.outlineTableColumn = column
			}
		}
		outlineView.style = .fullWidth
		outlineView.allowsMultipleSelection = true
		outlineView.usesAlternatingRowBackgroundColors = true
		outlineView.autosaveExpandedItems = false
		outlineView.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
		dataSource.panel = self
		outlineView.dataSource = dataSource
		outlineView.delegate = dataSource
		outlineView.registerForDraggedTypes([.panelItems, .fileURL])
		outlineView.setDraggingSourceOperationMask([.copy, .move, .generic], forLocal: true)
		outlineView.setDraggingSourceOperationMask(side == .local ? .copy : [], forLocal: false)
		outlineView.target = self
		outlineView.doubleAction = #selector(handleDoubleClick(_:))
		outlineView.onBecomeActive = { [weak self] () -> Void in
			guard let self: PanelViewController = self else {
				return
			}
			self.onActivate?(self)
		}
		outlineView.onTab = { [weak self] () -> Void in
			self?.onTab?()
		}
		outlineView.onReturn = { [weak self] () -> Void in
			guard let self: PanelViewController = self else {
				return
			}
			self.onOpenRequest?(self.selectedItems)
		}
	}

	@objc private func handleDoubleClick(_ sender: Any?) {
		let row: Int = outlineView.clickedRow
		guard row >= 0, let node: FileTreeNode = outlineView.item(atRow: row) as? FileTreeNode else {
			return
		}
		if node.isExpandable {
			toggleExpansion(of: node)
		} else {
			onOpenRequest?([node.item])
		}
	}

	func toggleSelectedDirectory() {
		guard outlineView.selectedRowIndexes.count == 1, let node: FileTreeNode = outlineView.item(atRow: outlineView.selectedRow) as? FileTreeNode, node.isExpandable else {
			return
		}
		toggleExpansion(of: node)
	}

	private func toggleExpansion(of node: FileTreeNode) {
		if outlineView.isItemExpanded(node) {
			outlineView.collapseItem(node)
		} else {
			outlineView.expandItem(node)
		}
	}

	private func select(chain: [FileTreeNode]) {
		outlineView.reloadData()
		for node: FileTreeNode in chain.dropFirst().dropLast() {
			outlineView.expandItem(node)
		}
		guard let last: FileTreeNode = chain.last, chain.count > 1 else {
			return
		}
		if last.isExpandable {
			outlineView.expandItem(last)
		}
		let row: Int = outlineView.row(forItem: last)
		if row >= 0 {
			outlineView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
			outlineView.scrollRowToVisible(row)
		}
	}

	private func reload(node: FileTreeNode) {
		let selectedPaths: Set<String> = Set(selectedItems.map(\.path))
		if node === treeModel?.root {
			outlineView.reloadData()
		} else {
			outlineView.reloadItem(node, reloadChildren: true)
		}
		restoreSelection(selectedPaths)
	}

	private func restoreSelection(_ paths: Set<String>) {
		var rows: IndexSet = IndexSet()
		for row: Int in 0..<outlineView.numberOfRows {
			if let node: FileTreeNode = outlineView.item(atRow: row) as? FileTreeNode, paths.contains(node.item.path) {
				rows.insert(row)
			}
		}
		outlineView.selectRowIndexes(rows, byExtendingSelection: false)
		selectionDidChange()
	}

	private func updateBorder() {
		view.layer?.borderWidth = isActive ? 2 : 1
		view.layer?.borderColor = isActive ? NSColor.controlAccentColor.cgColor : NSColor.separatorColor.cgColor
	}
}
