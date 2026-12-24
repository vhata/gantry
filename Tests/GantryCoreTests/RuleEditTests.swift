import Foundation
import Testing

@testable import GantryCore

private func rule(_ name: String, _ domain: String = "example.com") -> Rule {
    Rule(name: name, patterns: [URLPattern(kind: .domain, value: domain)])
}

private func edited(_ rule: Rule, name: String) -> Rule {
    var copy = rule
    copy.name = name
    return copy
}

@Test func savingAnUntouchedRuleIsNotAConflict() {
    let a = rule("a")
    let b = rule("b")
    #expect(RuleEdit.conflict(opened: a, saving: edited(a, name: "mine"), in: [a, b]) == nil)
}

@Test func aNewRuleHasNothingToConflictWith() {
    #expect(RuleEdit.conflict(opened: nil, saving: rule("new"), in: [rule("a")]) == nil)
    #expect(RuleEdit.conflict(opened: nil, saving: rule("new"), in: []) == nil)
}

@Test func aRuleChangedUnderTheEditorIsAConflict() {
    let a = rule("a")
    let outside = edited(a, name: "changed in the file")
    #expect(RuleEdit.conflict(opened: a, saving: edited(a, name: "mine"), in: [outside]) == .changed)
}

@Test func aRuleSwitchedOffUnderTheEditorIsAConflict() {
    let a = rule("a")
    var outside = a
    outside.enabled = false
    #expect(RuleEdit.conflict(opened: a, saving: edited(a, name: "mine"), in: [outside]) == .changed)
}

@Test func aRuleDeletedUnderTheEditorIsAConflict() {
    let a = rule("a")
    let b = rule("b")
    #expect(RuleEdit.conflict(opened: a, saving: edited(a, name: "mine"), in: [b]) == .deleted)
    #expect(RuleEdit.conflict(opened: a, saving: a, in: []) == .deleted)
}

@Test func aRuleThatOnlyMovedIsNotAConflict() {
    let a = rule("a")
    let b = rule("b")
    #expect(RuleEdit.conflict(opened: a, saving: edited(a, name: "mine"), in: [b, a]) == nil)
}

@Test func anOutsideChangeThatMatchesWhatIsBeingSavedIsNotAConflict() {
    let a = rule("a")
    let same = edited(a, name: "both")
    #expect(RuleEdit.conflict(opened: a, saving: same, in: [same]) == nil)
}

@Test func changesToOtherRulesAreNotAConflict() {
    let a = rule("a")
    let b = rule("b")
    #expect(RuleEdit.conflict(opened: a, saving: edited(a, name: "mine"), in: [a, edited(b, name: "other")]) == nil)
}

@Test func savingReplacesTheRuleWithTheSameIDWhereItIs() {
    let a = rule("a")
    let b = rule("b")
    let c = rule("c")
    let mine = edited(b, name: "mine")
    #expect(RuleEdit.saving(mine, into: [a, b, c]) == [a, mine, c])
}

@Test func savingARuleThatIsNotInTheListAddsItAtTheEnd() {
    let a = rule("a")
    let new = rule("new")
    #expect(RuleEdit.saving(new, into: [a]) == [a, new])
    #expect(RuleEdit.saving(new, into: []) == [new])
}
