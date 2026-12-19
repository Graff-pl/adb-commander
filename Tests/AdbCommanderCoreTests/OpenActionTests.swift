import Foundation
import Testing
@testable import AdbCommanderCore

@Test func singleDirectoryTogglesExpansion() {
	let folder: FileItem = .directory("/sdcard/DCIM")
	#expect(OpenActionResolver.resolve([folder]) == .toggleDirectory(folder))
}

@Test func filesInSelectionAreOpenedAndDirectoriesSkipped() {
	let a: FileItem = .file("/sdcard/a.txt", size: 1)
	let b: FileItem = .file("/sdcard/b.jpg", size: 2)
	#expect(OpenActionResolver.resolve([a, .directory("/sdcard/DCIM"), b]) == .openFiles([a, b]))
}

@Test func symlinksToFilesAreOpenableButOtherKindsAreNot() {
	let link: FileItem = FileItem(path: "/sdcard/link", name: "link", kind: .symlink(targetIsDirectory: false), size: 0, modified: Date(timeIntervalSince1970: 0), permissions: nil)
	let device: FileItem = FileItem(path: "/dev/null", name: "null", kind: .other, size: 0, modified: Date(timeIntervalSince1970: 0), permissions: nil)
	#expect(OpenActionResolver.resolve([link]) == .openFiles([link]))
	#expect(OpenActionResolver.resolve([device]) == .none)
	#expect(OpenActionResolver.resolve([]) == .none)
}

@Test func openableFilesListsOnlyFiles() {
	let a: FileItem = .file("/sdcard/a.txt", size: 1)
	#expect(OpenActionResolver.openableFiles([.directory("/sdcard"), a]) == [a])
}
