import Testing
@testable import AdbCommanderCore

@Test func resolverRemembersAllChoices() async {
	var resolver: ConflictResolver = ConflictResolver()
	let conflict: Conflict = Conflict(sourcePath: "/a", existing: .file("/b/a", size: 1))
	let counter: AskCounter = AskCounter(answer: .skipAll)
	#expect(await resolver.resolve(conflict, ask: counter.ask) == .skip)
	#expect(await resolver.resolve(conflict, ask: counter.ask) == .skip)
	#expect(await counter.count == 1)
}

@Test func resolverMapsSingleChoicesWithoutRemembering() async {
	var resolver: ConflictResolver = ConflictResolver()
	let conflict: Conflict = Conflict(sourcePath: "/a", existing: .file("/b/a", size: 1))
	let counter: AskCounter = AskCounter(answer: .replace)
	#expect(await resolver.resolve(conflict, ask: counter.ask) == .replace)
	#expect(await resolver.resolve(conflict, ask: counter.ask) == .replace)
	#expect(await counter.count == 2)
	var cancelling: ConflictResolver = ConflictResolver()
	#expect(await cancelling.resolve(conflict, ask: AskCounter(answer: .cancel).ask) == .cancel)
	var replacingAll: ConflictResolver = ConflictResolver()
	#expect(await replacingAll.resolve(conflict, ask: AskCounter(answer: .replaceAll).ask) == .replace)
}
