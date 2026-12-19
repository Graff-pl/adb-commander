import Foundation

public enum DeviceListingParser {
	private struct LstatRecord {
		let mode: UInt32
		let size: Int64
		let modified: TimeInterval
		let permissions: String
		let name: String
	}

	private static let fileTypeMask: UInt32 = 0xF000
	private static let directoryType: UInt32 = 0x4000
	private static let regularFileType: UInt32 = 0x8000
	private static let symlinkType: UInt32 = 0xA000

	public static func parse(_ output: String, directory: String) -> [FileItem] {
		let records: (lstat: [LstatRecord], followedModes: [String: UInt32]) = readRecords(output)
		return records.lstat.map { (record: LstatRecord) -> FileItem in
			makeItem(record, path: RemotePath.join(directory, record.name), followedModes: records.followedModes)
		}
	}

	public static func parseSingle(_ output: String, path: String) -> FileItem? {
		let records: (lstat: [LstatRecord], followedModes: [String: UInt32]) = readRecords(output)
		guard let record: LstatRecord = records.lstat.first else {
			return nil
		}
		let item: FileItem = makeItem(record, path: path, followedModes: records.followedModes)
		return FileItem(path: path, name: RemotePath.lastComponent(path), kind: item.kind, size: item.size, modified: item.modified, permissions: item.permissions)
	}

	private static func readRecords(_ output: String) -> (lstat: [LstatRecord], followedModes: [String: UInt32]) {
		var text: Substring = Substring(output)
		if text.hasSuffix("\n") {
			text = text.dropLast()
		}
		var rawRecords: [String] = []
		for line: Substring in text.split(separator: "\n", omittingEmptySubsequences: false) {
			if line.hasPrefix("@@") || line.hasPrefix("@L") {
				rawRecords.append(String(line))
				continue
			}
			if rawRecords.isEmpty {
				continue
			}
			rawRecords[rawRecords.count - 1] += "\n" + line
		}
		var lstatRecords: [LstatRecord] = []
		var followedModes: [String: UInt32] = [:]
		for raw: String in rawRecords {
			let body: Substring = raw.dropFirst(2)
			if raw.hasPrefix("@L") {
				let fields: [Substring] = body.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: false)
				guard fields.count == 2, let mode: UInt32 = UInt32(fields[0], radix: 16) else {
					continue
				}
				followedModes[RemotePath.lastComponent(String(fields[1]))] = mode
				continue
			}
			let fields: [Substring] = body.split(separator: " ", maxSplits: 4, omittingEmptySubsequences: false)
			guard fields.count == 5,
				let mode: UInt32 = UInt32(fields[0], radix: 16),
				let size: Int64 = Int64(fields[1]),
				let modified: TimeInterval = TimeInterval(fields[2])
			else {
				continue
			}
			lstatRecords.append(LstatRecord(mode: mode, size: size, modified: modified, permissions: String(fields[3]), name: RemotePath.lastComponent(String(fields[4]))))
		}
		return (lstatRecords, followedModes)
	}

	private static func makeItem(_ record: LstatRecord, path: String, followedModes: [String: UInt32]) -> FileItem {
		let kind: FileItemKind
		switch record.mode & fileTypeMask {
		case directoryType:
			kind = .directory
		case regularFileType:
			kind = .file
		case symlinkType:
			let followedMode: UInt32? = followedModes[record.name]
			kind = .symlink(targetIsDirectory: (followedMode ?? 0) & fileTypeMask == directoryType)
		default:
			kind = .other
		}
		return FileItem(path: path, name: record.name, kind: kind, size: record.size, modified: Date(timeIntervalSince1970: record.modified), permissions: record.permissions)
	}
}
