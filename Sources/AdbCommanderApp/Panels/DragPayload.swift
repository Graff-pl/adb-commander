import AdbCommanderCore
import AppKit

extension NSPasteboard.PasteboardType {
	static let panelItems: NSPasteboard.PasteboardType = NSPasteboard.PasteboardType("pl.graff.ADBCommander.items")
}

struct DragPayload: Codable, Equatable {
	let side: String
	let paths: [String]

	var panelSide: PanelSide? {
		switch side {
		case "local":
			return .local
		case "device":
			return .device
		default:
			return nil
		}
	}

	init(side: PanelSide, paths: [String]) {
		self.side = side == .local ? "local" : "device"
		self.paths = paths
	}

	static func read(from pasteboard: NSPasteboard) -> DragPayload? {
		guard let items: [NSPasteboardItem] = pasteboard.pasteboardItems else {
			return nil
		}
		let decoder: JSONDecoder = JSONDecoder()
		let payloads: [DragPayload] = items.compactMap { (item: NSPasteboardItem) -> DragPayload? in
			guard let data: Data = item.data(forType: .panelItems) else {
				return nil
			}
			return try? decoder.decode(DragPayload.self, from: data)
		}
		guard let first: DragPayload = payloads.first else {
			return nil
		}
		return DragPayload(side: first.panelSide ?? .local, paths: payloads.flatMap(\.paths))
	}

	static func readFileURLs(from pasteboard: NSPasteboard) -> [String] {
		let urls: [URL] = (pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
		return urls.map(\.path)
	}
}
