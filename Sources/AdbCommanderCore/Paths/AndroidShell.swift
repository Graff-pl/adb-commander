import Foundation

public enum AndroidShell {
	public static func quote(_ value: String) -> String {
		return "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
	}
}
