public enum DeviceListingCommand {
	static let lstatFormat: String = "'@@%f %s %Y %A %n'"
	static let followFormat: String = "'@L%f %n'"

	public static func listScript(directory: String) -> String {
		let target: String = AndroidShell.quote(directory.hasSuffix("/") ? directory : directory + "/")
		return "find \(target) -mindepth 1 -maxdepth 1 -exec stat -c \(lstatFormat) {} +; s=$?; find \(target) -mindepth 1 -maxdepth 1 -type l -exec stat -L -c \(followFormat) {} + 2>/dev/null; exit $s"
	}

	public static func statScript(path: String) -> String {
		let target: String = AndroidShell.quote(path)
		return "stat -c \(lstatFormat) -- \(target); s=$?; [ -L \(target) ] && stat -L -c \(followFormat) -- \(target) 2>/dev/null; exit $s"
	}
}
