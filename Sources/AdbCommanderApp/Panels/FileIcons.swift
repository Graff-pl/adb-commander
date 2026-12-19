import AdbCommanderCore
import AppKit
import UniformTypeIdentifiers

@MainActor
enum FileIcons {
	private static var cache: [String: NSImage] = [:]

	static func icon(for node: FileTreeNode) -> NSImage {
		if case .permissionDenied = node.loadError {
			return symbol("lock.fill")
		}
		let item: FileItem = node.item
		let base: NSImage
		if item.isDirectoryLike {
			base = cached("folder") { () -> NSImage in NSWorkspace.shared.icon(for: .folder) }
		} else {
			let fileExtension: String = (item.name as NSString).pathExtension.lowercased()
			base = cached("ext:\(fileExtension)") { () -> NSImage in
				NSWorkspace.shared.icon(for: UTType(filenameExtension: fileExtension) ?? .data)
			}
		}
		if case .symlink = item.kind {
			return cached("link:\(item.isDirectoryLike):\((item.name as NSString).pathExtension.lowercased())") { () -> NSImage in badged(base) }
		}
		return base
	}

	private static func cached(_ key: String, make: () -> NSImage) -> NSImage {
		if let image: NSImage = cache[key] {
			return image
		}
		let image: NSImage = make()
		cache[key] = image
		return image
	}

	private static func symbol(_ name: String) -> NSImage {
		return cached("symbol:\(name)") { () -> NSImage in
			NSImage(systemSymbolName: name, accessibilityDescription: nil) ?? NSImage()
		}
	}

	private static func badged(_ base: NSImage) -> NSImage {
		let size: NSSize = NSSize(width: 32, height: 32)
		let badge: NSImage? = NSImage(systemSymbolName: "arrow.up.forward.square.fill", accessibilityDescription: nil)
		return NSImage(size: size, flipped: false) { (rect: NSRect) -> Bool in
			base.draw(in: rect)
			badge?.draw(in: NSRect(x: 0, y: 0, width: rect.width * 0.45, height: rect.height * 0.45))
			return true
		}
	}
}
