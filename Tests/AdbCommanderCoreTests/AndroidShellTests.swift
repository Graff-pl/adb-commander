import Testing
@testable import AdbCommanderCore

@Test func quotesHostileStrings() {
	#expect(AndroidShell.quote("plain") == "'plain'")
	#expect(AndroidShell.quote("it's") == "'it'\\''s'")
	#expect(AndroidShell.quote("$HOME `x` \"q\"") == "'$HOME `x` \"q\"'")
	#expect(AndroidShell.quote("-rf") == "'-rf'")
	#expect(AndroidShell.quote("zażółć 🎉\nnext") == "'zażółć 🎉\nnext'")
}
