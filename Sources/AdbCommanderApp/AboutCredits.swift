import AppKit

@MainActor
enum AboutCredits {
	static let authorName: String = "Graff"
	static let websiteTitle: String = "www.graff.pl"
	static let websiteURL: URL = URL(string: "https://www.graff.pl")!

	static func make() -> NSAttributedString {
		let paragraph: NSMutableParagraphStyle = NSMutableParagraphStyle()
		paragraph.alignment = .center
		let base: [NSAttributedString.Key: Any] = [
			.font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
			.foregroundColor: NSColor.labelColor,
			.paragraphStyle: paragraph,
		]
		let credits: NSMutableAttributedString = NSMutableAttributedString(string: String(format: String(localized: "Author: %@", bundle: .localization), authorName) + "\n", attributes: base)
		var link: [NSAttributedString.Key: Any] = base
		link[.link] = websiteURL
		credits.append(NSAttributedString(string: websiteTitle, attributes: link))
		return credits
	}
}
