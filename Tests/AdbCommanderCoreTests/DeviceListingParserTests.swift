import Foundation
import Testing
@testable import AdbCommanderCore

@Test func parsesSyntheticRecords() {
	let output: String = "@@81a4 1234 1700000000 -rw-rw---- /sdcard/Download/a b's $x.txt\n@@41f9 3452 1700000001 drwxrwx--x /sdcard/Download/.hidden\n@@a1ff 21 1700000002 lrwxrwxrwx /sdcard/Download/link\n@L41f9 /sdcard/Download/link\n"
	let items: [FileItem] = DeviceListingParser.parse(output, directory: "/sdcard/Download")
	#expect(items.count == 3)
	#expect(items[0] == FileItem(path: "/sdcard/Download/a b's $x.txt", name: "a b's $x.txt", kind: .file, size: 1234, modified: Date(timeIntervalSince1970: 1_700_000_000), permissions: "-rw-rw----"))
	#expect(items[1].isHidden)
	#expect(items[2].kind == .symlink(targetIsDirectory: true))
}

@Test func parsesNameWithNewline() {
	let output: String = "@@81a4 5 1700000000 -rw-rw---- /sdcard/x/first\nsecond.txt\n@@81a4 6 1700000000 -rw-rw---- /sdcard/x/zażółć 🎉.txt\n"
	let items: [FileItem] = DeviceListingParser.parse(output, directory: "/sdcard/x")
	#expect(items.map(\.name) == ["first\nsecond.txt", "zażółć 🎉.txt"])
}

@Test func brokenSymlinkIsNotDirectoryLike() {
	let output: String = "@@a1ff 9 1700000000 lrwxrwxrwx /sdcard/x/dangling\n"
	#expect(DeviceListingParser.parse(output, directory: "/sdcard/x").first?.kind == .symlink(targetIsDirectory: false))
}

@Test func parsesTenThousandRecordsQuickly() {
	let output: String = (0..<10_000).map { (index: Int) -> String in "@@81a4 100 1700000000 -rw-rw---- /sdcard/DCIM/Camera/IMG_\(index).jpg" }.joined(separator: "\n")
	let clock: ContinuousClock = ContinuousClock()
	let elapsed: Duration = clock.measure {
		_ = DeviceListingParser.parse(output, directory: "/sdcard/DCIM/Camera")
	}
	#expect(elapsed < .milliseconds(500))
}

@Test func parsesSingleItemWithFollowedSymlink() {
	let output: String = "@@a1ff 21 1700000002 lrwxrwxrwx /sdcard\n@L41f9 /sdcard\n"
	let item: FileItem? = DeviceListingParser.parseSingle(output, path: "/sdcard")
	#expect(item?.kind == .symlink(targetIsDirectory: true))
	#expect(item?.name == "sdcard")
}

@Test func listScriptQuotesAndFollowsSymlinkedDirectory() {
	let script: String = DeviceListingCommand.listScript(directory: "/sdcard")
	#expect(script.hasPrefix("find '/sdcard/' -mindepth 1 -maxdepth 1 -exec stat -c '@@%f %s %Y %A %n' {} +"))
	#expect(DeviceListingCommand.listScript(directory: "/").hasPrefix("find '/' "))
}

@Test func parsesRealSdcardFixture() throws {
	let output: String = try Fixture.text("listing-sdcard.txt")
	let items: [FileItem] = DeviceListingParser.parse(output, directory: "/sdcard")
	#expect(items.contains { (item: FileItem) -> Bool in item.name == "DCIM" && item.kind == .directory && item.path == "/sdcard/DCIM" })
	#expect(items.contains { (item: FileItem) -> Bool in item.name == "Download" && item.isDirectoryLike })
}

@Test func parsesRootSymlinkToDirectory() throws {
	let output: String = try Fixture.text("listing-root.txt")
	let items: [FileItem] = DeviceListingParser.parse(output, directory: "/")
	let sdcard: FileItem? = items.first { (item: FileItem) -> Bool in item.name == "sdcard" }
	#expect(sdcard?.kind == .symlink(targetIsDirectory: true))
	#expect(sdcard?.isDirectoryLike == true)
	#expect(sdcard?.path == "/sdcard")
}
