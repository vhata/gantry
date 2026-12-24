import Foundation
import Testing

@testable import GantryCore

// What a load followed by a save does to the parts of config.json this build does not understand.

private func load(_ json: String) throws -> Config {
    try Config.load(from: Data(json.utf8)).config
}

/// The bytes a save writes, in the format `ConfigFile.write` uses.
private func saved(_ config: Config) throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    return try encoder.encode(config)
}

private func object(_ data: Data) throws -> NSDictionary {
    try #require(try JSONSerialization.jsonObject(with: data) as? NSDictionary)
}

private func object(_ json: String) throws -> NSDictionary { try object(Data(json.utf8)) }

/// The `rules` array of a save, as JSON objects.
private func savedRules(_ config: Config) throws -> [Any] {
    try #require(try object(try saved(config))["rules"] as? [Any])
}

/// The names of the saved rules in order, with "?" for an entry that has none.
private func savedNames(_ config: Config) throws -> [String] {
    try savedRules(config).map { ($0 as? NSDictionary)?["name"] as? String ?? "?" }
}

/// Upper case, because that is how a save writes an id and these are compared as text.
private func uuid(_ digit: Character) -> String {
    "00000000-0000-0000-0000-" + String(repeating: digit, count: 12).uppercased()
}

/// A rule this build reads.
private func readable(_ name: String, _ digit: Character) -> String {
    """
    {"id": "\(uuid(digit))", "name": "\(name)", "enabled": true, "patterns": [], "sourceApps": ["com.example.app"],
     "action": {"type": "prompt"}}
    """
}

/// A rule this build skips: its pattern kind is not one it knows.
private func unread(_ name: String) -> String {
    """
    {"name": "\(name)", "patterns": [{"kind": "glob-v2", "value": "x", "flags": ["i"]}],
     "action": {"type": "prompt"}, "schedule": {"days": [1, 2]}}
    """
}

private func file(rules: [String]) -> String {
    #"{"rules": [\#(rules.joined(separator: ", "))]}"#
}

// MARK: Rules that could not be read

@Test func unreadRuleIsSavedWhereItWas() throws {
    let config = try load(file(rules: [readable("A", "a"), unread("U"), readable("B", "b")]))
    #expect(config.rules.map(\.name) == ["A", "B"])
    #expect(try savedNames(config) == ["A", "U", "B"])
}

@Test func unreadRuleIsSavedWithEverythingItHeld() throws {
    let config = try load(file(rules: [readable("A", "a"), unread("U")]))
    let rule = try #require(try savedRules(config).last as? NSDictionary)
    #expect(rule == (try object(unread("U"))))
}

@Test func unreadRulesAtTheStartAndInARowKeepTheirPlaces() throws {
    let config = try load(
        file(rules: [unread("U1"), "7", readable("A", "a"), unread("U2"), unread("U3"), readable("B", "b")]))
    #expect(try savedNames(config) == ["U1", "?", "A", "U2", "U3", "B"])
    #expect(try savedRules(config)[1] as? Int == 7)
}

@Test func fileOfOnlyUnreadRulesKeepsThemAll() throws {
    let config = try load(file(rules: [unread("U1"), unread("U2")]))
    #expect(config.rules.isEmpty)
    #expect(try savedNames(config) == ["U1", "U2"])
}

@Test func ruleAddedInSettingsGoesAfterEverythingInTheFile() throws {
    var config = try load(file(rules: [readable("A", "a"), unread("U"), readable("B", "b"), unread("V")]))
    config.rules.append(Rule(name: "C"))
    #expect(try savedNames(config) == ["A", "U", "B", "V", "C"])
}

@Test func unreadRuleFollowsTheRuleBeforeItWhenThatRuleIsMoved() throws {
    var config = try load(file(rules: [readable("A", "a"), unread("U1"), readable("B", "b"), unread("U2")]))
    config.rules.swapAt(0, 1)
    #expect(try savedNames(config) == ["B", "U2", "A", "U1"])
}

@Test func unreadRuleFallsBackToTheNearestEarlierRuleThatIsLeft() throws {
    let json = file(rules: [
        readable("A", "a"), unread("U1"), readable("B", "b"), unread("U2"), readable("C", "c"),
    ])
    var config = try load(json)
    config.rules.removeAll { $0.name == "B" }
    #expect(try savedNames(config) == ["A", "U1", "U2", "C"])

    // B is gone and A has moved below C: U2 still goes with A, the nearest rule that was above it.
    config.rules.swapAt(0, 1)
    #expect(try savedNames(config) == ["C", "A", "U1", "U2"])
}

@Test func unreadRuleGoesFirstWhenNoEarlierRuleIsLeft() throws {
    var config = try load(file(rules: [readable("A", "a"), unread("U"), readable("B", "b")]))
    config.rules.removeAll { $0.name == "A" }
    #expect(try savedNames(config) == ["U", "B"])
    config.rules.removeAll()
    #expect(try savedNames(config) == ["U"])
}

@Test func unreadRuleIsNotRepeatedWhenTwoRulesShareAnID() throws {
    let config = try load(file(rules: [readable("A", "a"), unread("U"), readable("A again", "a")]))
    #expect(try savedNames(config) == ["A", "U", "A again"])
}

@Test func unreadRuleIsStillReportedAfterASave() throws {
    let first = try Config.load(from: Data(file(rules: [readable("A", "a"), unread("U")]).utf8))
    let second = try Config.load(from: try saved(first.config))
    #expect(second.problems == first.problems)
    #expect(second.config == first.config)
}

// MARK: Keys this build does not know, inside a rule

private let ruleWithNewKeys = """
    {"id": "\(uuid("a"))", "name": "newer", "enabled": false, "sourceApps": [], "schedule": {"days": [1, 2]},
     "patterns": [{"id": "\(uuid("1"))", "kind": "domain", "value": "a.com", "caseSensitive": true},
                  {"id": "\(uuid("2"))", "kind": "regex", "value": "^x"}],
     "action": {"type": "open", "bundleID": "com.example.browser", "private": true}}
    """

@Test func unknownKeysInARuleItsPatternsAndItsActionLoadWithoutComplaint() throws {
    let result = try Config.load(from: Data(file(rules: [ruleWithNewKeys]).utf8))
    #expect(result.problems.isEmpty)
    let rule = try #require(result.config.rules.first)
    #expect(rule.name == "newer")
    #expect(rule.patterns.map(\.value) == ["a.com", "^x"])
    #expect(rule.action == .open(Target(bundleID: "com.example.browser")))
}

@Test func unknownKeysInARuleItsPatternsAndItsActionSurviveASave() throws {
    let config = try load(file(rules: [ruleWithNewKeys]))
    let rule = try #require(try savedRules(config).first as? NSDictionary)
    #expect(rule == (try object(ruleWithNewKeys)))
}

@Test func unknownKeysSurviveEditsToTheSameRule() throws {
    var config = try load(file(rules: [ruleWithNewKeys]))
    config.stripTracking = false
    config.rules[0].name = "renamed"
    config.rules[0].enabled = true
    config.rules[0].patterns[0].value = "b.com"
    config.rules[0].patterns.append(URLPattern(kind: .contains, value: "/new/"))

    let rule = try #require(try savedRules(config).first as? NSDictionary)
    #expect(rule["name"] as? String == "renamed")
    #expect(rule["schedule"] as? NSDictionary == ["days": [1, 2]])
    let patterns = try #require(rule["patterns"] as? [NSDictionary])
    #expect(patterns.count == 3)
    #expect(patterns[0]["value"] as? String == "b.com")
    #expect(patterns[0]["caseSensitive"] as? Bool == true)
    #expect(patterns[1].count == 3)
    #expect(patterns[2].count == 3)
    #expect((rule["action"] as? NSDictionary)?["private"] as? Bool == true)
}

@Test func unknownPatternKeysSurviveThePatternBeingRebuilt() throws {
    // The rule editor rebuilds each pattern from its id, kind and trimmed value when it saves.
    var config = try load(file(rules: [ruleWithNewKeys]))
    config.rules[0].patterns = config.rules[0].patterns.reversed().map {
        URLPattern(id: $0.id, kind: $0.kind, value: $0.value)
    }
    let rule = try #require(try savedRules(config).first as? NSDictionary)
    let patterns = try #require(rule["patterns"] as? [NSDictionary])
    #expect(patterns.map { $0["value"] as? String } == ["^x", "a.com"])
    #expect(patterns[0].count == 3)
    #expect(patterns[1]["caseSensitive"] as? Bool == true)
}

@Test func unknownKeysOfADeletedPatternAreNotSaved() throws {
    var config = try load(file(rules: [ruleWithNewKeys]))
    config.rules[0].patterns.removeFirst()
    let rule = try #require(try savedRules(config).first as? NSDictionary)
    let patterns = try #require(rule["patterns"] as? [NSDictionary])
    #expect(patterns.count == 1)
    #expect(patterns[0].count == 3)
}

// MARK: Actions this build does not understand

private let newerAction = #"{"type": "open-in-container", "container": "Work", "bundleID": "org.mozilla.firefox"}"#

private func ruleWithAction(_ action: String) -> String {
    #"{"id": "\#(uuid("a"))", "name": "r", "enabled": true, "patterns": [], "sourceApps": [], "action": \#(action)}"#
}

@Test func unknownActionTypeStillAsksAndIsSavedAsItWasRead() throws {
    var config = try load(file(rules: [ruleWithAction(newerAction)]))
    #expect(config.rules.first?.action == .prompt)

    config.rules[0].name = "renamed"
    config.rules.append(Rule(name: "another"))
    let rule = try #require(try savedRules(config).first as? NSDictionary)
    #expect(rule["action"] as? NSDictionary == (try object(newerAction)))
}

@Test func unknownActionTypeIsReplacedOnceTheActionIsChanged() throws {
    var config = try load(file(rules: [ruleWithAction(newerAction)]))
    config.rules[0].action = .open(Target(bundleID: "com.example.browser"))
    let rule = try #require(try savedRules(config).first as? NSDictionary)
    #expect(rule["action"] as? NSDictionary == ["type": "open", "bundleID": "com.example.browser"])
}

@Test func unknownKeysInAnActionGoWhenTheActionIsChanged() throws {
    var config = try load(file(rules: [ruleWithNewKeys]))
    config.rules[0].action = .fallback
    let rule = try #require(try savedRules(config).first as? NSDictionary)
    #expect(rule["action"] as? NSDictionary == ["type": "default"])
}

@Test func unknownDefaultActionStillAsksAndIsSavedAsItWasRead() throws {
    let json = #"{"defaultAction": \#(newerAction), "stripTracking": true}"#
    var config = try load(json)
    #expect(config.defaultAction == .prompt)
    config.stripTracking = false
    #expect(try object(try saved(config))["defaultAction"] as? NSDictionary == (try object(newerAction)))

    config.defaultAction = .open(Target(bundleID: "b", profile: "Default"))
    #expect(
        try object(try saved(config))["defaultAction"] as? NSDictionary
            == ["type": "open", "bundleID": "b", "profile": "Default"])
}

@Test func unknownKeysInTheDefaultActionSurviveASave() throws {
    let action = #"{"type": "open", "bundleID": "b", "private": true}"#
    let config = try load(#"{"defaultAction": \#(action)}"#)
    #expect(config.defaultAction == .open(Target(bundleID: "b")))
    #expect(try object(try saved(config))["defaultAction"] as? NSDictionary == (try object(action)))
}

@Test func understoodActionIsSavedTheWayThisBuildWritesIt() throws {
    // Nothing here is unknown, so nothing is carried: the null goes, as it always has.
    let config = try load(file(rules: [ruleWithAction(#"{"type": "open", "bundleID": "b", "profile": null}"#)]))
    let rule = try #require(try savedRules(config).first as? NSDictionary)
    #expect(rule["action"] as? NSDictionary == ["type": "open", "bundleID": "b"])
}

// MARK: Rules and patterns written without an id

private let rulesWithoutIDs = """
    {"rules": [{"name": "bare", "patterns": [{"kind": "domain", "value": "a.com"}, {"kind": "domain", "value": "a.com"}]},
               {"name": "bare", "patterns": [{"kind": "domain", "value": "a.com"}, {"kind": "domain", "value": "a.com"}]},
               {"name": "other"}]}
    """

@Test func ruleWithoutAnIDGetsTheSameOneOnEveryLoad() throws {
    let first = try load(rulesWithoutIDs)
    let second = try load(rulesWithoutIDs)
    #expect(first == second)
    #expect(first.rules.map(\.id) == second.rules.map(\.id))
    #expect(first.rules.flatMap(\.patterns).map(\.id) == second.rules.flatMap(\.patterns).map(\.id))
}

@Test func identicalRulesAndPatternsWithoutIDsGetDifferentOnes() throws {
    let config = try load(rulesWithoutIDs)
    #expect(Set(config.rules.map(\.id)).count == 3)
    #expect(Set(config.rules.flatMap(\.patterns).map(\.id)).count == 4)
}

@Test func idMadeUpForARuleIsNotTakenFromAnotherRule() throws {
    let config = try load(#"{"rules": [{"name": "bare"}, \#(readable("A", "a"))]}"#)
    #expect(config.rules[1].id == UUID(uuidString: uuid("a")))
    #expect(config.rules[0].id != config.rules[1].id)
}

@Test func idMadeUpForARuleIsTheOneSaved() throws {
    let config = try load(rulesWithoutIDs)
    let again = try load(String(decoding: try saved(config), as: UTF8.self))
    #expect(again == config)
}

@Test func ruleDecodedOnItsOwnWithoutAnIDIsStableToo() throws {
    let data = Data(#"{"name": "bare", "patterns": [{"value": "a.com"}]}"#.utf8)
    let first = try JSONDecoder().decode(Rule.self, from: data)
    #expect(try JSONDecoder().decode(Rule.self, from: data) == first)
}

// MARK: A file this build understands in full

private func everySetting() -> Config {
    var config = Config()
    config.defaultAction = .open(Target(bundleID: "com.example.browser", profile: "Profile 1"))
    config.promptModifier = .option
    config.stripTracking = false
    config.rules = [
        Rule(
            name: "one", enabled: false,
            patterns: [URLPattern(kind: .regex, value: "^https://x/"), URLPattern(kind: .wildcard, value: "*.y/*")],
            sourceApps: ["com.example.app"], action: .open(Target(bundleID: "com.example.other"))),
        Rule(name: "two", patterns: [URLPattern(value: "z.com")], action: .fallback),
        Rule(name: "three", sourceApps: ["com.example.app"], action: .prompt),
    ]
    config.pickerOverrides = ["com.example.browser#Profile 1": true, "com.example.other": false]
    config.pickerOrder = ["com.example.other", "com.example.browser"]
    config.handoffs = ["discord": true, "spotify": false]
    return config
}

@Test func understoodFileIsSavedByteForByteAsBefore() throws {
    let config = everySetting()
    let plain = try saved(config)
    let reloaded = try Config.load(from: plain)
    #expect(reloaded.problems.isEmpty)
    #expect(reloaded.config == config)
    #expect(try saved(reloaded.config) == plain)
}

@Test func understoodFileHoldsNothingCarriedOver() throws {
    let config = try Config.load(from: try saved(everySetting())).config
    #expect(config.unreadRules.isEmpty)
    #expect(config.unknownKeys.isEmpty)
    #expect(config.defaultActionAsRead == nil)
    #expect(config.rules.allSatisfy { $0.extras == RuleExtras() })
}

@Test func savedFormOfAnUnderstoodFileIsPinned() throws {
    // The layout a save has always produced, so a change to it is a decision and not an accident.
    var config = Config()
    config.rules = [
        Rule(
            id: try #require(UUID(uuidString: uuid("a"))), name: "r",
            patterns: [URLPattern(id: try #require(UUID(uuidString: uuid("1"))), kind: .domain, value: "a.com")],
            sourceApps: ["s"], action: .open(Target(bundleID: "b", profile: "p")))
    ]
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let expected =
        #"{"defaultAction":{"type":"prompt"},"handoffs":{},"pickerOrder":[],"pickerOverrides":{},"#
        + #""promptModifier":"function","rules":[{"action":{"bundleID":"b","profile":"p","type":"open"},"#
        + #""enabled":true,"id":"\#(uuid("a"))","name":"r","patterns":[{"id":"\#(uuid("1"))","#
        + #""kind":"domain","value":"a.com"}],"sourceApps":["s"]}],"stripTracking":true}"#
    #expect(String(decoding: try encoder.encode(config), as: UTF8.self) == expected)
}

@Test func newerFileComesBackTheSameFromDisk() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("gantry-tests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("config.json")
    let json = """
        {"futureSwitch": true, "defaultAction": \(newerAction),
         "rules": [\(unread("U1")), \(ruleWithNewKeys), \(unread("U2")), \(ruleWithAction(newerAction))]}
        """
    try Data(json.utf8).write(to: url)

    guard case .loaded(let first, _) = ConfigFile.read(at: url) else {
        Issue.record("expected .loaded")
        return
    }
    let written = try ConfigFile.write(first.config, to: url)
    let original = try object(json)
    let after = try object(written)
    #expect(after["futureSwitch"] as? Bool == true)
    #expect(after["defaultAction"] as? NSDictionary == original["defaultAction"] as? NSDictionary)
    #expect(after["rules"] as? NSArray == original["rules"] as? NSArray)

    // A second load and save changes nothing further.
    guard case .loaded(let second, _) = ConfigFile.read(at: url) else {
        Issue.record("expected .loaded")
        return
    }
    #expect(second == first)
    #expect(try ConfigFile.write(second.config, to: url) == written)
}

// MARK: Whether the settings changed

@Test func whatIsCarriedOverCountsWhenComparingSettings() throws {
    // The app saves when the settings differ from before, and takes an outside edit when the file
    // differs from memory. An edit to a part this build cannot read has to count as a difference,
    // or the next save would write the old version of that part back.
    let base = try load(file(rules: [ruleWithNewKeys, unread("U")]))
    #expect(base == (try load(file(rules: [ruleWithNewKeys, unread("U")]))))

    #expect(base != (try load(file(rules: [ruleWithNewKeys, unread("U, edited")]))))
    #expect(base != (try load(file(rules: [ruleWithNewKeys]))))
    #expect(base != (try load(file(rules: [unread("U"), ruleWithNewKeys]))))
    #expect(
        base != (try load(file(rules: [ruleWithNewKeys.replacingOccurrences(of: "[1, 2]", with: "[3]"), unread("U")]))))
    let otherPatternKey = ruleWithNewKeys.replacingOccurrences(
        of: #""caseSensitive": true"#, with: #""caseSensitive": false"#)
    #expect(base != (try load(file(rules: [otherPatternKey, unread("U")]))))
    let otherActionKey = ruleWithNewKeys.replacingOccurrences(of: #""private": true"#, with: #""private": false"#)
    #expect(base != (try load(file(rules: [otherActionKey, unread("U")]))))
}

@Test func settingsBuiltInMemoryEqualTheirOwnSavedForm() throws {
    let config = everySetting()
    #expect(try Config.load(from: try saved(config)).config == config)
    #expect(try JSONDecoder().decode(Config.self, from: try JSONEncoder().encode(config)) == config)
}
