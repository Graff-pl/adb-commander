import AppKit

@MainActor
enum AboutCredits {
	static let authorName: String = "Graff"
	static let websiteTitle: String = "www.graff.pl"
	static let websiteURL: URL = URL(string: "https://www.graff.pl")!
	static let repositoryTitle: String = "github.com/kkniekrasz/adb-commander"
	static let repositoryURL: URL = URL(string: "https://github.com/kkniekrasz/adb-commander")!

	static func make() -> NSAttributedString {
		let paragraph: NSMutableParagraphStyle = NSMutableParagraphStyle()
		paragraph.alignment = .center
		let base: [NSAttributedString.Key: Any] = [
			.font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
			.foregroundColor: NSColor.labelColor,
			.paragraphStyle: paragraph,
		]
		let credits: NSMutableAttributedString = NSMutableAttributedString(string: String(format: String(localized: "Author: %@", bundle: .localization), authorName) + "\n", attributes: base)
		credits.append(makeLink(title: websiteTitle, url: websiteURL, base: base))
		credits.append(NSAttributedString(string: "\n", attributes: base))
		credits.append(makeLink(title: repositoryTitle, url: repositoryURL, base: base))
		return credits
	}

	private static func makeLink(title: String, url: URL, base: [NSAttributedString.Key: Any]) -> NSAttributedString {
		var attributes: [NSAttributedString.Key: Any] = base
		attributes[.link] = url
		return NSAttributedString(string: title, attributes: attributes)
	}
}
