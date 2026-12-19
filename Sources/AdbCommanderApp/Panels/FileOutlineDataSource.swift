import AdbCommanderCore
import AppKit

extension NSUserInterfaceItemIdentifier {
	static let nameColumn: NSUserInterfaceItemIdentifier = NSUserInterfaceItemIdentifier("name")
	static let sizeColumn: NSUserInterfaceItemIdentifier = NSUserInterfaceItemIdentifier("size")
	static let dateColumn: NSUserInterfaceItemIdentifier = NSUserInterfaceItemIdentifier("date")
	static let permissionsColumn: NSUserInterfaceItemIdentifier = NSUserInterfaceItemIdentifier("permissions")
}

@MainActor
final class FileOutlineDataSource: NSObject, NSOutlineViewDataSource, NSOutlineViewDelegate {
	weak var panel: PanelViewController?
	var model: FileTreeModel?
	private let byteFormatter: ByteCountFormatter = ByteCountFormatter()
	private let dateFormatter: DateFormatter = {
		let formatter: DateFormatter = DateFormatter()
		formatter.dateStyle = .short
		formatter.timeStyle = .short
		return formatter
	}()

	func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
		guard let model: FileTreeModel = model else {
			return 0
		}
		let node: FileTreeNode = (item as? FileTreeNode) ?? model.root
		return model.visibleChildren(of: node).count
	}

	func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
		guard let model: FileTreeModel = model else {
			return NSNull()
		}
		let node: FileTreeNode = (item as? FileTreeNode) ?? model.root
		return model.visibleChildren(of: node)[index]
	}

	func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
		return (item as? FileTreeNode)?.isExpandable ?? false
	}

	func outlineViewItemWillExpand(_ notification: Notification) {
		guard let node: FileTreeNode = notification.userInfo?["NSObject"] as? FileTreeNode, node.children == nil, let model: FileTreeModel = model else {
			return
		}
		let outlineView: NSOutlineView? = notification.object as? NSOutlineView
		Task { @MainActor in
			await model.loadChildren(of: node)
			if self.model === model {
				outlineView?.reloadItem(node, reloadChildren: true)
			}
		}
	}

	func outlineView(_ outlineView: NSOutlineView, pasteboardWriterForItem item: Any) -> (any NSPasteboardWriting)? {
		guard let node: FileTreeNode = item as? FileTreeNode, let panel: PanelViewController = panel, let data: Data = try? JSONEncoder().encode(DragPayload(side: panel.side, paths: [node.item.path])) else {
			return nil
		}
		let pasteboardItem: NSPasteboardItem = NSPasteboardItem()
		pasteboardItem.setData(data, forType: .panelItems)
		if panel.side == .local {
			pasteboardItem.setString(URL(fileURLWithPath: node.item.path).absoluteString, forType: .fileURL)
		}
		return pasteboardItem
	}

	func outlineView(_ outlineView: NSOutlineView, validateDrop info: any NSDraggingInfo, proposedItem item: Any?, proposedChildIndex index: Int) -> NSDragOperation {
		guard let panel: PanelViewController = panel, panel.isOperational, (info.draggingSource as? NSOutlineView) !== outlineView else {
			return []
		}
		guard acceptedSource(info, panel: panel) != nil else {
			return []
		}
		let node: FileTreeNode? = item as? FileTreeNode
		if let node: FileTreeNode = node, !node.item.isDirectoryLike {
			let parent: FileTreeNode? = node.parent === model?.root ? nil : node.parent
			outlineView.setDropItem(parent, dropChildIndex: NSOutlineViewDropOnItemIndex)
		} else if index != NSOutlineViewDropOnItemIndex {
			outlineView.setDropItem(node, dropChildIndex: NSOutlineViewDropOnItemIndex)
		}
		switch FileOutlineDataSource.transferKind(for: info.draggingSourceOperationMask) {
		case .some(.copy):
			return .copy
		case .some(.move):
			return .generic
		case .none:
			return []
		}
	}

	static func transferKind(for mask: NSDragOperation) -> TransferKind? {
		if mask.contains(.copy) {
			return .copy
		}
		if mask.contains(.generic) || mask.contains(.move) {
			return .move
		}
		return nil
	}

	func outlineView(_ outlineView: NSOutlineView, acceptDrop info: any NSDraggingInfo, item: Any?, childIndex index: Int) -> Bool {
		guard let panel: PanelViewController = panel, let source: (PanelSide, [String]) = acceptedSource(info, panel: panel) else {
			return false
		}
		let targetDirectory: String
		if let node: FileTreeNode = item as? FileTreeNode {
			targetDirectory = node.item.isDirectoryLike ? node.item.path : RemotePath.parent(node.item.path)
		} else {
			targetDirectory = TargetResolver.targetDirectory(selected: nil, side: panel.side, panelRootPath: panel.panelRootPath)
		}
		guard let kind: TransferKind = FileOutlineDataSource.transferKind(for: info.draggingSourceOperationMask) else {
			return false
		}
		panel.onDrop?(source.0, source.1, targetDirectory, kind)
		return true
	}

	private func acceptedSource(_ info: any NSDraggingInfo, panel: PanelViewController) -> (PanelSide, [String])? {
		if let payload: DragPayload = DragPayload.read(from: info.draggingPasteboard), let side: PanelSide = payload.panelSide {
			return side == panel.side.opposite && !payload.paths.isEmpty ? (side, payload.paths) : nil
		}
		guard panel.side == .device else {
			return nil
		}
		let paths: [String] = DragPayload.readFileURLs(from: info.draggingPasteboard)
		return paths.isEmpty ? nil : (.local, paths)
	}

	func outlineViewSelectionDidChange(_ notification: Notification) {
		panel?.selectionDidChange()
	}

	func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
		guard let node: FileTreeNode = item as? FileTreeNode, let identifier: NSUserInterfaceItemIdentifier = tableColumn?.identifier else {
			return nil
		}
		let cell: NSTableCellView = (outlineView.makeView(withIdentifier: identifier, owner: self) as? NSTableCellView) ?? makeCell(identifier: identifier)
		let item: FileItem = node.item
		switch identifier {
		case .nameColumn:
			cell.textField?.stringValue = item.name
			cell.imageView?.image = FileIcons.icon(for: node)
			cell.textField?.textColor = item.isHidden ? .secondaryLabelColor : .labelColor
		case .sizeColumn:
			cell.textField?.stringValue = item.isDirectoryLike ? "--" : byteFormatter.string(fromByteCount: item.size)
		case .dateColumn:
			cell.textField?.stringValue = item.modified.timeIntervalSince1970 > 0 ? dateFormatter.string(from: item.modified) : ""
		default:
			cell.textField?.stringValue = item.permissions ?? ""
		}
		return cell
	}

	private func makeCell(identifier: NSUserInterfaceItemIdentifier) -> NSTableCellView {
		let cell: NSTableCellView = NSTableCellView()
		cell.identifier = identifier
		let textField: NSTextField = NSTextField(labelWithString: "")
		textField.lineBreakMode = .byTruncatingMiddle
		textField.translatesAutoresizingMaskIntoConstraints = false
		cell.addSubview(textField)
		cell.textField = textField
		if identifier == .nameColumn {
			let imageView: NSImageView = NSImageView()
			imageView.translatesAutoresizingMaskIntoConstraints = false
			imageView.imageScaling = .scaleProportionallyUpOrDown
			cell.addSubview(imageView)
			cell.imageView = imageView
			textField.delegate = panel
			NSLayoutConstraint.activate([
				imageView.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
				imageView.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
				imageView.widthAnchor.constraint(equalToConstant: 16),
				imageView.heightAnchor.constraint(equalToConstant: 16),
				textField.leadingAnchor.constraint(equalTo: imageView.trailingAnchor, constant: 4),
				textField.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -2),
				textField.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
			])
		} else {
			textField.alignment = identifier == .sizeColumn ? .right : .left
			textField.textColor = .secondaryLabelColor
			NSLayoutConstraint.activate([
				textField.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
				textField.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -2),
				textField.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
			])
		}
		return cell
	}
}
