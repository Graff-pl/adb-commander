public struct AdbExecutableLocator: Sendable {
	private let overridePath: String?
	private let environment: [String: String]
	private let homeDirectory: String
	private let bundledPath: String?
	private let isExecutable: @Sendable (String) -> Bool
	private let resolveRealPath: @Sendable (String) -> String

	public init(overridePath: String?, environment: [String: String], homeDirectory: String, bundledPath: String?, isExecutable: @escaping @Sendable (String) -> Bool, resolveRealPath: @escaping @Sendable (String) -> String) {
		self.overridePath = overridePath
		self.environment = environment
		self.homeDirectory = homeDirectory
		self.bundledPath = bundledPath
		self.isExecutable = isExecutable
		self.resolveRealPath = resolveRealPath
	}

	public func candidates() -> [String] {
		var ordered: [String] = []
		if let overridePath: String = overridePath, !overridePath.isEmpty {
			ordered.append(overridePath)
		}
		for variable: String in ["ANDROID_HOME", "ANDROID_SDK_ROOT"] {
			if let sdk: String = environment[variable], !sdk.isEmpty {
				ordered.append(RemotePath.join(sdk, "platform-tools/adb"))
			}
		}
		ordered.append(RemotePath.join(homeDirectory, "Library/Android/sdk/platform-tools/adb"))
		ordered.append("/opt/homebrew/bin/adb")
		ordered.append("/usr/local/bin/adb")
		if let bundledPath: String = bundledPath {
			ordered.append(bundledPath)
		}
		var seenRealPaths: Set<String> = []
		var result: [String] = []
		for path: String in ordered where isExecutable(path) {
			let realPath: String = resolveRealPath(path)
			if seenRealPaths.contains(realPath) {
				continue
			}
			seenRealPaths.insert(realPath)
			result.append(path)
		}
		return result
	}
}
