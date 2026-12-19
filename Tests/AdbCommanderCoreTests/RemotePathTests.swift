import Testing
@testable import AdbCommanderCore

@Test func joinsDirectoryAndName() {
	#expect(RemotePath.join("/sdcard", "DCIM") == "/sdcard/DCIM")
	#expect(RemotePath.join("/", "sdcard") == "/sdcard")
	#expect(RemotePath.join("/sdcard/", "a b") == "/sdcard/a b")
}

@Test func parentAndLastComponent() {
	#expect(RemotePath.parent("/sdcard/DCIM/x.jpg") == "/sdcard/DCIM")
	#expect(RemotePath.parent("/sdcard") == "/")
	#expect(RemotePath.parent("/") == "/")
	#expect(RemotePath.lastComponent("/sdcard/DCIM/") == "DCIM")
}

@Test func normalizesDotSegments() {
	#expect(RemotePath.normalize("/sdcard/./a/../b//c/") == "/sdcard/b/c")
	#expect(RemotePath.normalize("/../etc") == nil)
	#expect(RemotePath.normalize("relative/path") == nil)
}

@Test func insideCheckIsComponentWise() {
	#expect(RemotePath.isInside("/sdcard/adb-commander-test/x", base: "/sdcard/adb-commander-test"))
	#expect(RemotePath.isInside("/sdcard/adb-commander-test", base: "/sdcard/adb-commander-test"))
	#expect(!RemotePath.isInside("/sdcard/adb-commander-test-other/x", base: "/sdcard/adb-commander-test"))
	#expect(!RemotePath.isInside("/sdcard/adb-commander-test/../DCIM", base: "/sdcard/adb-commander-test"))
}
