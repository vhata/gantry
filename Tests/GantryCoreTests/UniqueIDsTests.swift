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
    let rules = UniqueIDs.rules([Rule(id: taken, name: "a"), Rule(id: taken, name: "b")]) { supply.removeFirst() }
    #expect(rules.map(\.id) == [taken, free])
}
