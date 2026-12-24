import Foundation
import Testing

@testable import GantryCore

private func decode(_ json: String) throws -> Config {
    try JSONDecoder().decode(Config.self, from: Data(json.utf8))
}

private let goodRule = """
    {"id": "11111111-1111-1111-1111-111111111111", "name": "good", "enabled": true,
     "patterns": [{"id": "22222222-2222-2222-2222-222222222222", "kind": "domain", "value": "a.com"}],
     "sourceApps": [], "action": {"type": "open", "bundleID": "com.example.browser"}}
    """

private let goodRuleID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!

// MARK: Fields that may be left out

@Test func ruleWithoutIDOrEnabledStillLoads() throws {
    let config = try decode(
        #"{"rules": [{"name": "bare", "patterns": [{"kind": "domain", "value": "a.com"}]}]}"#)
    #expect(config.rules.count == 1)
    #expect(config.rules.first?.name == "bare")
    #expect(config.rules.first?.enabled == true)
    #expect(config.rules.first?.action == .prompt)
    #expect(config.rules.first?.patterns.map(\.value) == ["a.com"])
}

@Test func patternWithoutIDStillLoads() throws {
    let config = try decode(
        #"{"rules": [{"patterns": [{"kind": "contains", "value": "/pull/"}], "action": {"type": "prompt"}}]}"#)
    #expect(config.rules.first?.patterns.first?.kind == .contains)
    #expect(config.rules.first?.patterns.first?.value == "/pull/")
}

// MARK: A bad rule costs only that rule

@Test func ruleWhoseOpenActionHasNoBundleIDIsSkippedAndTheRestKept() throws {
    let load = try Config.load(
        from: Data(#"{"rules": [{"name": "broken", "action": {"type": "open"}}, \#(goodRule)]}"#.utf8))
    #expect(load.config.rules.map(\.id) == [goodRuleID])
    #expect(load.problems.count == 1)
    #expect(load.problems.first?.contains("Rule 1") == true)
}

@Test func ruleWithAnUnknownPatternKindIsSkippedRatherThanWidened() throws {
    // Dropping only the pattern would leave a rule that matches every link from Slack.
    let json = """
        {"rules": [\(goodRule),
          {"name": "newer", "sourceApps": ["com.tinyspeck.slackmacgap"],
           "patterns": [{"kind": "glob-v2", "value": "x"}], "action": {"type": "prompt"}}]}
        """
    let load = try Config.load(from: Data(json.utf8))
    #expect(load.config.rules.map(\.id) == [goodRuleID])
    #expect(load.problems.first?.contains("Rule 2") == true)
}

@Test func ruleWithAWrongTypeIsSkipped() throws {
    let load = try Config.load(
        from: Data(#"{"rules": [{"enabled": "yes"}, 7, \#(goodRule), {"id": "not-a-uuid"}]}"#.utf8))
    #expect(load.config.rules.map(\.id) == [goodRuleID])
    #expect(load.problems.count == 3)
}

@Test func plainDecoderIsJustAsLenient() throws {
    let config = try decode(#"{"rules": [{"action": {"type": "open"}}, \#(goodRule)]}"#)
    #expect(config.rules.map(\.id) == [goodRuleID])
}

// MARK: A bad top-level value costs only that setting

@Test func unknownModifierFallsBackAndKeepsTheRules() throws {
    let load = try Config.load(
        from: Data(#"{"promptModifier": "hyper", "stripTracking": false, "rules": [\#(goodRule)]}"#.utf8))
    #expect(load.config.promptModifier == .function)
    #expect(load.config.stripTracking == false)
    #expect(load.config.rules.map(\.id) == [goodRuleID])
    #expect(load.problems.count == 1)
    #expect(load.problems.first?.contains("promptModifier") == true)
}

@Test func defaultActionWithoutBundleIDBecomesPrompt() throws {
    let load = try Config.load(from: Data(#"{"defaultAction": {"type": "open"}, "rules": [\#(goodRule)]}"#.utf8))
    #expect(load.config.defaultAction == .prompt)
    #expect(load.config.rules.count == 1)
    #expect(load.problems.first?.contains("defaultAction") == true)
}

@Test func wronglyTypedTopLevelValuesFallBackOneByOne() throws {
    let json = """
        {"stripTracking": "yes", "rules": {"not": "a list"}, "pickerOrder": 3,
         "pickerOverrides": {"a": true, "b": "maybe", "c": false}, "handoffs": {"discord": 1, "spotify": true},
         "defaultAction": {"type": "open", "bundleID": "com.example.browser"}}
        """
    let load = try Config.load(from: Data(json.utf8))
    #expect(load.config.stripTracking == true)
    #expect(load.config.rules.isEmpty)
    #expect(load.config.pickerOrder.isEmpty)
    #expect(load.config.pickerOverrides == ["a": true, "c": false])
    #expect(load.config.handoffs == ["spotify": true])
    #expect(load.config.defaultAction == .open(Target(bundleID: "com.example.browser")))
    #expect(load.problems.count == 5)
}

@Test func nullValuesCountAsAbsent() throws {
    let load = try Config.load(from: Data(#"{"rules": null, "promptModifier": null, "pickerOverrides": null}"#.utf8))
    #expect(load.config == Config())
    #expect(load.problems.isEmpty)
}

@Test func cleanFileReportsNoProblems() throws {
    var config = Config()
    config.rules = [Rule(name: "r", patterns: [URLPattern(kind: .regex, value: "^x")], action: .fallback)]
    config.handoffs = ["discord": true]
    let load = try Config.load(from: try JSONEncoder().encode(config))
    #expect(load.config == config)
    #expect(load.problems.isEmpty)
}

@Test func fileThatIsNotASettingsObjectThrows() {
    #expect(throws: (any Error).self) { try Config.load(from: Data("[1, 2]".utf8)) }
    #expect(throws: (any Error).self) { try Config.load(from: Data("{ not json".utf8)) }
    #expect(throws: (any Error).self) { try Config.load(from: Data()) }
}

// MARK: Picker overrides with an empty key

@Test func emptyPickerOverrideKeysNameNoApp() throws {
    // "".split(separator: "#")[0] and "#".split(separator: "#")[0] both trap: split drops empty
    // pieces, so there is no first element. That took the app down at launch and on reload.
    let config = try decode(
        ##"{"pickerOverrides": {"": true, "#": true, "#Profile 1": true, "com.a": true, "com.b#Work": true, "com.c": false, "com.d#": true}}"##
    )
    #expect(config.handAddedBundleIDs == ["com.a", "com.b", "com.d"])
}

@Test func bundleIDOfATargetKey() {
    #expect(Target.bundleID(ofKey: "com.a") == "com.a")
    #expect(Target.bundleID(ofKey: "com.a#Profile 1") == "com.a")
    #expect(Target.bundleID(ofKey: "com.a#x#y") == "com.a")
    #expect(Target.bundleID(ofKey: "") == nil)
    #expect(Target.bundleID(ofKey: "#") == nil)
    #expect(Target.bundleID(ofKey: "#Default") == nil)
}

// MARK: Keys this build does not know

@Test func unknownTopLevelKeysSurviveASave() throws {
    let json = """
        {"stripTracking": false, "futureSwitch": true, "futureList": [1, 2.5, "x", null, {"k": [false]}],
         "futureCount": 9007199254740993}
        """
    var config = try decode(json)
    config.stripTracking = true
    config.rules.append(Rule(name: "added here"))
    let saved = try JSONSerialization.jsonObject(with: try JSONEncoder().encode(config)) as? NSDictionary
    let original = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? NSDictionary
    #expect(saved?["futureSwitch"] as? Bool == true)
    #expect((saved?["futureList"] as? NSArray) == (original?["futureList"] as? NSArray))
    #expect((saved?["futureCount"] as? NSNumber)?.int64Value == 9_007_199_254_740_993)
    #expect(saved?["stripTracking"] as? Bool == true)
    #expect((saved?["rules"] as? NSArray)?.count == 1)
}

@Test func unknownKeysDoNotCountAsProblemsAndRoundTrip() throws {
    let data = Data(#"{"futureSwitch": {"a": 1}}"#.utf8)
    let load = try Config.load(from: data)
    #expect(load.problems.isEmpty)
    #expect(load.config != Config())
    #expect(try Config.load(from: try JSONEncoder().encode(load.config)).config == load.config)
}

@Test func savedFileKeepsItsKeyNames() throws {
    var config = Config()
    config.defaultAction = .open(Target(bundleID: "b"))
    let object = try JSONSerialization.jsonObject(with: try JSONEncoder().encode(config)) as? [String: Any]
    #expect(
        Set(object?.keys.map { $0 } ?? []) == [
            "defaultAction", "promptModifier", "stripTracking", "rules", "pickerOverrides", "pickerOrder", "handoffs",
        ])
}

// MARK: The file on disk

private func scratchDirectory() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("gantry-tests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

@Test func missingFileIsAFirstRun() throws {
    let directory = try scratchDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    guard case .missing = ConfigFile.read(at: directory.appendingPathComponent("config.json")) else {
        Issue.record("expected .missing")
        return
    }
}

@Test func fileThatCannotBeReadIsNotAFirstRun() throws {
    let directory = try scratchDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    // A directory where the file should be: it exists, and reading it fails.
    let url = directory.appendingPathComponent("config.json")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    guard case .unreadable(_, let data) = ConfigFile.read(at: url) else {
        Issue.record("expected .unreadable")
        return
    }
    #expect(data == nil)
}

@Test func fileThatDoesNotParseIsUnreadableAndKeepsItsBytes() throws {
    let directory = try scratchDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("config.json")
    try Data("{ nope".utf8).write(to: url)
    guard case .unreadable(_, let data) = ConfigFile.read(at: url) else {
        Issue.record("expected .unreadable")
        return
    }
    #expect(data == Data("{ nope".utf8))
}

@Test func readableFileLoadsWithItsProblems() throws {
    let directory = try scratchDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("config.json")
    try Data(#"{"rules": [{"action": {"type": "open"}}, \#(goodRule)]}"#.utf8).write(to: url)
    guard case .loaded(let load, _) = ConfigFile.read(at: url) else {
        Issue.record("expected .loaded")
        return
    }
    #expect(load.config.rules.map(\.id) == [goodRuleID])
    #expect(load.problems.count == 1)
}

@Test func savingThroughASymlinkKeepsTheSymlink() throws {
    let directory = try scratchDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let fm = FileManager.default
    let real = directory.appendingPathComponent("dotfiles/gantry.json")
    try fm.createDirectory(at: real.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data("{}".utf8).write(to: real)
    let link = directory.appendingPathComponent("config.json")
    try fm.createSymbolicLink(at: link, withDestinationURL: real)

    var config = Config()
    config.stripTracking = false
    let written = try ConfigFile.write(config, to: link)

    #expect((try? fm.destinationOfSymbolicLink(atPath: link.path)) != nil)
    #expect(try Data(contentsOf: real) == written)
    #expect(try Config.load(from: Data(contentsOf: link)).config == config)
}

@Test func savingThroughADanglingSymlinkCreatesItsTarget() throws {
    let directory = try scratchDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let fm = FileManager.default
    let real = directory.appendingPathComponent("elsewhere/gantry.json")
    let link = directory.appendingPathComponent("config.json")
    try fm.createSymbolicLink(at: link, withDestinationURL: real)
    guard case .missing = ConfigFile.read(at: link) else {
        Issue.record("expected .missing")
        return
    }
    let written = try ConfigFile.write(Config(), to: link)
    #expect((try? fm.destinationOfSymbolicLink(atPath: link.path)) != nil)
    #expect(try Data(contentsOf: real) == written)
}

@Test func problemsReadAsSentences() throws {
    let json = """
        {"promptModifier": "hyper", "handoffs": {"discord": 1},
         "rules": [{"action": {"type": "open"}}, {"patterns": [{"kind": "glob-v2"}]}, {"enabled": "yes"}]}
        """
    #expect(
        try Config.load(from: Data(json.utf8)).problems == [
            #""promptModifier" could not be read and was left at its default (unrecognised value)."#,
            #"Rule 1 could not be read and was skipped ("bundleID" is missing in action)."#,
            #"Rule 2 could not be read and was skipped (unrecognised value in patterns, item 1, kind)."#,
            #"Rule 3 could not be read and was skipped (wrong kind of value in enabled)."#,
            #""handoffs" entry "discord" is not true or false and was ignored."#,
        ])
}

@Test func savingCreatesTheDirectoryAndFile() throws {
    let directory = try scratchDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("nested/config.json")
    let written = try ConfigFile.write(Config(), to: url)
    #expect(try Data(contentsOf: url) == written)
}
