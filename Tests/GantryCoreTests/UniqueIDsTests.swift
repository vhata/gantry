import Foundation
import Testing

@testable import GantryCore

@Test func rulesWithDistinctIDsComeBackUnchanged() {
    let rules = [
        Rule(name: "a", patterns: [URLPattern(value: "a.com"), URLPattern(value: "b.com")]),
        Rule(name: "b", sourceApps: ["com.example"]),
    ]
    #expect(UniqueIDs.rules(rules) == rules)
    #expect(UniqueIDs.rules([]) == [])
}

@Test func aLaterRuleWithARepeatedIDGetsANewOne() {
    let id = UUID()
    let first = Rule(id: id, name: "first", patterns: [URLPattern(value: "a.com")])
    let copy = Rule(id: id, name: "copy", enabled: false, patterns: [URLPattern(value: "b.com")], action: .fallback)
    let other = Rule(name: "other")
    let result = UniqueIDs.rules([first, copy, other, copy])

    #expect(result.count == 4)
    #expect(Set(result.map(\.id)).count == 4)
    #expect(result[0] == first)
    #expect(result[2] == other)
    // Only the id differs, and the order is kept.
    for index in [1, 3] {
        var restored = result[index]
        #expect(restored.id != id)
        restored.id = id
        #expect(restored == copy)
    }
}

@Test func anEditToTheSecondOfTwoRulesWithOneIDLandsOnTheSecond() {
    let id = UUID()
    let rules = UniqueIDs.rules([Rule(id: id, name: "first"), Rule(id: id, name: "second")])
    var mine = rules[1]
    mine.name = "edited"
    let saved = RuleEdit.saving(mine, into: rules)
    #expect(saved.map(\.name) == ["first", "edited"])
}

@Test func repeatedPatternIDsInsideARuleGetNewOnes() {
    let id = UUID()
    let rule = Rule(
        name: "r",
        patterns: [
            URLPattern(id: id, kind: .domain, value: "a.com"),
            URLPattern(id: id, kind: .contains, value: "/b/"),
        ])
    let result = UniqueIDs.rules([rule])
    #expect(result[0].id == rule.id)
    #expect(result[0].patterns[0] == rule.patterns[0])
    #expect(result[0].patterns[1].id != id)
    #expect(result[0].patterns.map(\.kind) == [.domain, .contains])
    #expect(result[0].patterns.map(\.value) == ["a.com", "/b/"])
}

@Test func theSamePatternIDInTwoRulesIsLeftAlone() {
    let id = UUID()
    let rules = [
        Rule(name: "a", patterns: [URLPattern(id: id, value: "a.com")]),
        Rule(name: "b", patterns: [URLPattern(id: id, value: "b.com")]),
    ]
    #expect(UniqueIDs.rules(rules) == rules)
}

@Test func aNewIDThatIsAlreadyTakenIsNotUsed() {
    let taken = UUID()
    let free = UUID()
    var supply = [taken, taken, free]
    let rules = UniqueIDs.rules([Rule(id: taken, name: "a"), Rule(id: taken, name: "b")]) { _, _ in supply.removeFirst()
    }
    #expect(rules.map(\.id) == [taken, free])
}

// MARK: The same file gives the same ids on every load

private let sharedID = "11111111-1111-4111-8111-111111111111"
private let sharedPatternID = "22222222-2222-4222-8222-222222222222"

private let fileWithSharedIDs = """
    {"rules": [
      {"id": "\(sharedID)", "name": "first", "patterns": [
        {"id": "\(sharedPatternID)", "kind": "domain", "value": "a.com"},
        {"id": "\(sharedPatternID)", "kind": "domain", "value": "b.com"},
        {"id": "\(sharedPatternID)", "kind": "domain", "value": "c.com"}]},
      {"id": "\(sharedID)", "name": "copy"},
      {"id": "33333333-3333-4333-8333-333333333333", "name": "other"},
      {"id": "\(sharedID)", "name": "copy"}]}
    """

/// What the app holds after reading `json`: the decoded settings with ids made unique.
private func settled(_ json: String) throws -> Config {
    var config = try Config.load(from: Data(json.utf8)).config
    config.rules = UniqueIDs.rules(config.rules)
    return config
}

@Test func aFileWithSharedRuleIDsGivesTheSameIDsOnEveryLoad() throws {
    let first = try settled(fileWithSharedIDs)
    let second = try settled(fileWithSharedIDs)
    #expect(first == second)
    #expect(first.rules.map(\.id) == second.rules.map(\.id))
    #expect(Set(first.rules.map(\.id)).count == 4)
    #expect(first.rules[0].id == UUID(uuidString: sharedID))
    #expect(first.rules.map(\.name) == ["first", "copy", "other", "copy"])
}

@Test func aFileWithSharedPatternIDsGivesTheSameIDsOnEveryLoad() throws {
    let first = try settled(fileWithSharedIDs).rules[0].patterns
    let second = try settled(fileWithSharedIDs).rules[0].patterns
    #expect(first == second)
    #expect(Set(first.map(\.id)).count == 3)
    #expect(first[0].id == UUID(uuidString: sharedPatternID))
    #expect(first.map(\.value) == ["a.com", "b.com", "c.com"])
}

@Test func aFileWithoutSharedIDsIsLeftAsItWasRead() throws {
    let json = """
        {"rules": [
          {"id": "\(sharedID)", "name": "a", "patterns": [{"id": "\(sharedPatternID)", "value": "a.com"}]},
          {"name": "no id", "patterns": [{"value": "b.com"}, {"id": "\(sharedPatternID)", "value": "c.com"}]}]}
        """
    let read = try Config.load(from: Data(json.utf8)).config
    #expect(try settled(json) == read)
}

@Test func replacementIDsDoNotDependOnTheRulesAroundThem() {
    let id = UUID()
    let pair = [Rule(id: id, name: "first"), Rule(id: id, name: "copy")]
    let alone = UniqueIDs.rules(pair)
    let amongOthers = UniqueIDs.rules([Rule(name: "above")] + pair + [Rule(name: "below")])
    #expect(amongOthers[2].id == alone[1].id)
}

@Test func anIDWrittenInTheFileIsNotGivenToAnEarlierRuleAsAReplacement() {
    // After a save the replacement id is in the file. Pasting the first rule again, above the
    // rule that now holds it, must not take the id away from that rule.
    let id = UUID()
    let replacement = UniqueIDs.rules([Rule(id: id, name: "first"), Rule(id: id, name: "copy")])[1].id
    let rules = [Rule(id: id, name: "first"), Rule(id: id, name: "pasted"), Rule(id: replacement, name: "copy")]
    let first = UniqueIDs.rules(rules)
    #expect(first == UniqueIDs.rules(rules))
    #expect(Set(first.map(\.id)).count == 3)
    #expect(first[0].id == id)
    #expect(first[2].id == replacement)
}

@Test func aPatternIDWrittenInTheFileIsNotGivenToAnEarlierPatternAsAReplacement() {
    let id = UUID()
    func rule(_ patterns: [URLPattern]) -> Rule { Rule(id: id, name: "r", patterns: patterns) }
    let replacement = UniqueIDs.rules([rule([URLPattern(id: id, value: "a.com"), URLPattern(id: id, value: "b.com")])])[
        0
    ]
    .patterns[1].id
    let patterns = [
        URLPattern(id: id, value: "a.com"), URLPattern(id: id, value: "pasted.com"),
        URLPattern(id: replacement, value: "b.com"),
    ]
    let first = UniqueIDs.rules([rule(patterns)])[0].patterns
    #expect(first == UniqueIDs.rules([rule(patterns)])[0].patterns)
    #expect(Set(first.map(\.id)).count == 3)
    #expect(first[0].id == id)
    #expect(first[2].id == replacement)
}
