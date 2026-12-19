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
