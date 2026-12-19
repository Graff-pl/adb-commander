import Foundation
@testable import AdbCommanderCore

enum Fixture {
	static func text(_ name: String) throws -> String {
		guard let url: URL = Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Fixtures") else {
			throw FileSystemError.notFound(path: name)
		}
		return try String(contentsOf: url, encoding: .utf8)
	}
}
