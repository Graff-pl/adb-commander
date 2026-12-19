public enum RemotePath {
	public static func join(_ directory: String, _ name: String) -> String {
		if directory.hasSuffix("/") {
			return directory + name
		}
		return directory + "/" + name
	}

	public static func parent(_ path: String) -> String {
		let components: [Substring] = path.split(separator: "/", omittingEmptySubsequences: true)
		if components.count <= 1 {
			return "/"
		}
		return "/" + components.dropLast().joined(separator: "/")
	}

	public static func lastComponent(_ path: String) -> String {
		let components: [Substring] = path.split(separator: "/", omittingEmptySubsequences: true)
		guard let last: Substring = components.last else {
			return "/"
		}
		return String(last)
	}

	public static func normalize(_ path: String) -> String? {
		guard path.hasPrefix("/") else {
			return nil
		}
		var stack: [Substring] = []
		for component: Substring in path.split(separator: "/", omittingEmptySubsequences: true) {
			if component == "." {
				continue
			}
			if component == ".." {
				if stack.isEmpty {
					return nil
				}
				stack.removeLast()
				continue
			}
			stack.append(component)
		}
		return "/" + stack.joined(separator: "/")
	}

	public static func isInside(_ path: String, base: String) -> Bool {
		guard let normalizedPath: String = normalize(path), let normalizedBase: String = normalize(base) else {
			return false
		}
		let pathComponents: [Substring] = normalizedPath.split(separator: "/", omittingEmptySubsequences: true)
		let baseComponents: [Substring] = normalizedBase.split(separator: "/", omittingEmptySubsequences: true)
		if pathComponents.count < baseComponents.count {
			return false
		}
		return Array(pathComponents.prefix(baseComponents.count)) == baseComponents
	}
}
