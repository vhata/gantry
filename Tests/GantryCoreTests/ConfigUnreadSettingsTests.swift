import Foundation
import Testing

@testable import GantryCore

// What a load followed by a save does to a setting whose value this build cannot read. Each kind
// of setting is checked the same way: it loads as its default, a save writes back what the file
// had, changing the setting writes the new value, and two loads of the file are equal.

private func load(_ json: String) throws -> Config {
    try Config.load(from: Data(json.utf8)).config
}

private func problems(_ json: String) throws -> [String] {
    try Config.load(from: Data(json.utf8)).problems
}

/// The bytes a save writes, in the format `ConfigFile.write` uses.
private func savedData(_ config: Config) throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    return try encoder.encode(config)
}

/// A save, as a JSON object.
private func saved(_ config: Config) throws -> NSDictionary {
    try #require(try JSONSerialization.jsonObject(with: try savedData(config)) as? NSDictionary)
}

private func object(_ json: String) throws -> NSDictionary {
    try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? NSDictionary)
}

// MARK: promptModifier

@Test func modifierThisBuildDoesNotKnowIsSavedAsItWas() throws {
    let json = #"{"promptModifier": "hyper", "stripTracking": true}"#
    var config = try load(json)
    #expect(config.promptModifier == .function)
    #expect(try problems(json).count == 1)
    #expect(try saved(config)["promptModifier"] as? String == "hyper")

    // A change to something else leaves it alone.
    config.stripTracking = false
    config.rules.append(Rule(name: "added"))
    #expect(try saved(config)["promptModifier"] as? String == "hyper")
    #expect(try saved(config)["stripTracking"] as? Bool == false)

    config.promptModifier = .option
    #expect(try saved(config)["promptModifier"] as? String == "option")

    #expect(try load(json) == (try load(json)))
}

@Test func modifierOfTheWrongKindIsSavedAsItWas() throws {
    let config = try load(#"{"promptModifier": {"key": "f19", "held": 2}}"#)
    #expect(config.promptModifier == .function)
    #expect(try saved(config)["promptModifier"] as? NSDictionary == ["key": "f19", "held": 2])
}

// MARK: stripTracking

@Test func stripTrackingThatIsNotABooleanIsSavedAsItWas() throws {
    let json = #"{"stripTracking": "except-utm", "promptModifier": "shift"}"#
    var config = try load(json)
    #expect(config.stripTracking == true)
    #expect(try problems(json).count == 1)
    #expect(try saved(config)["stripTracking"] as? String == "except-utm")

    config.promptModifier = .command
    #expect(try saved(config)["stripTracking"] as? String == "except-utm")

    config.stripTracking = false
    #expect(try saved(config)["stripTracking"] as? Bool == false)

    #expect(try load(json) == (try load(json)))
}

// MARK: pickerOrder

@Test func pickerOrderThatIsNotAListIsSavedAsItWas() throws {
    let json = #"{"pickerOrder": {"pinned": ["com.a"], "rest": "by-name"}}"#
    var config = try load(json)
    #expect(config.pickerOrder.isEmpty)
    #expect(try problems(json).count == 1)
    #expect(try saved(config)["pickerOrder"] as? NSDictionary == ["pinned": ["com.a"], "rest": "by-name"])

    config.stripTracking = false
    #expect(try saved(config)["pickerOrder"] as? NSDictionary == ["pinned": ["com.a"], "rest": "by-name"])

    config.pickerOrder = ["com.b", "com.a"]
    #expect(try saved(config)["pickerOrder"] as? [String] == ["com.b", "com.a"])

    #expect(try load(json) == (try load(json)))
}

@Test func pickerOrderHoldingSomethingOtherThanTextIsSavedAsItWas() throws {
    let config = try load(#"{"pickerOrder": ["com.a", {"group": "work"}, "com.b"]}"#)
    #expect(config.pickerOrder.isEmpty)
    #expect(try saved(config)["pickerOrder"] as? NSArray == ["com.a", ["group": "work"], "com.b"])
}

// MARK: rules

@Test func rulesThatAreNotAListAreSavedAsTheyWere() throws {
    let json = #"{"rules": {"work": [{"name": "a"}], "home": []}}"#
    var config = try load(json)
    #expect(config.rules.isEmpty)
    #expect(config.unreadRules.isEmpty)
    #expect(try problems(json).count == 1)
    #expect(try saved(config)["rules"] as? NSDictionary == ["work": [["name": "a"]], "home": []])

    config.stripTracking = false
    #expect(try saved(config)["rules"] as? NSDictionary == ["work": [["name": "a"]], "home": []])

    // A rule added in Settings: the list is what is written.
    config.rules.append(Rule(name: "added"))
    let rules = try #require(try saved(config)["rules"] as? [NSDictionary])
    #expect(rules.map { $0["name"] as? String } == ["added"])

    #expect(try load(json) == (try load(json)))
}

// MARK: defaultAction

@Test func defaultActionThatOpensNothingIsSavedAsItWas() throws {
    let json = #"{"defaultAction": {"type": "open"}, "stripTracking": true}"#
    var config = try load(json)
    #expect(config.defaultAction == .prompt)
    #expect(try problems(json).count == 1)
    #expect(try saved(config)["defaultAction"] as? NSDictionary == ["type": "open"])

    config.stripTracking = false
    #expect(try saved(config)["defaultAction"] as? NSDictionary == ["type": "open"])

    config.defaultAction = .open(Target(bundleID: "com.example.browser"))
    #expect(
        try saved(config)["defaultAction"] as? NSDictionary == ["type": "open", "bundleID": "com.example.browser"])

    #expect(try load(json) == (try load(json)))
}

@Test func defaultActionWithAFieldOfTheWrongKindIsSavedAsItWas() throws {
    let profile = #"{"type": "open", "bundleID": "com.example.browser", "profile": {"name": "Work"}}"#
    let config = try load(#"{"defaultAction": \#(profile)}"#)
    #expect(config.defaultAction == .prompt)
    #expect(try saved(config)["defaultAction"] as? NSDictionary == (try object(profile)))

    let list = try load(#"{"defaultAction": ["open", "com.example.browser"]}"#)
    #expect(list.defaultAction == .prompt)
    #expect(try saved(list)["defaultAction"] as? [String] == ["open", "com.example.browser"])
}

// MARK: pickerOverrides

@Test func pickerOverrideThatIsNotTrueOrFalseIsSavedAsItWas() throws {
    let json = #"{"pickerOverrides": {"com.a": true, "com.b": "when-running", "com.c": false, "com.d": null}}"#
    var config = try load(json)
    #expect(config.pickerOverrides == ["com.a": true, "com.c": false])
    #expect(try problems(json).count == 2)
    #expect(
        try saved(config)["pickerOverrides"] as? NSDictionary == (try object(json))["pickerOverrides"] as? NSDictionary)

    // Other entries come and go around it.
    config.pickerOverrides["com.a"] = nil
    config.pickerOverrides["com.e"] = true
    #expect(
        try saved(config)["pickerOverrides"] as? NSDictionary
            == ["com.b": "when-running", "com.c": false, "com.d": NSNull(), "com.e": true])

    // Switched in Settings: that is what is written.
    config.pickerOverrides["com.b"] = false
    #expect(
        try saved(config)["pickerOverrides"] as? NSDictionary
            == ["com.b": false, "com.c": false, "com.d": NSNull(), "com.e": true])

    #expect(try load(json) == (try load(json)))
}

@Test func pickerOverrideSetUnderAnotherSpellingReplacesTheEntryThatWasNotRead() throws {
    // Keys are compared without regard to the case of the bundle identifier, so these are one app.
    var config = try load(##"{"pickerOverrides": {"com.Example.B#Work": "when-running"}}"##)
    config.pickerOverrides["com.example.b#Work"] = true
    #expect(try saved(config)["pickerOverrides"] as? NSDictionary == ["com.example.b#Work": true])

    // A different profile is a different entry.
    config.pickerOverrides = ["com.example.b#work": true]
    #expect(
        try saved(config)["pickerOverrides"] as? NSDictionary
            == ["com.Example.B#Work": "when-running", "com.example.b#work": true])
}

@Test func pickerOverridesThatAreNotAnObjectAreSavedAsTheyWere() throws {
    let json = #"{"pickerOverrides": ["com.a", "com.b"]}"#
    var config = try load(json)
    #expect(config.pickerOverrides.isEmpty)
    #expect(try problems(json).count == 1)
    #expect(try saved(config)["pickerOverrides"] as? [String] == ["com.a", "com.b"])

    config.pickerOverrides["com.c"] = true
    #expect(try saved(config)["pickerOverrides"] as? NSDictionary == ["com.c": true])

    #expect(try load(json) == (try load(json)))
}

// MARK: handoffs

@Test func handoffThatIsNotTrueOrFalseIsSavedAsItWas() throws {
    let json = #"{"handoffs": {"discord": {"only": ["channels"]}, "spotify": true, "music": 1}}"#
    var config = try load(json)
    #expect(config.handoffs == ["spotify": true])
    #expect(config.isHandoffEnabled(.discord) == false)
    #expect(try problems(json).count == 2)
    #expect(try saved(config)["handoffs"] as? NSDictionary == (try object(json))["handoffs"] as? NSDictionary)

    config.setHandoff(.spotify, enabled: false)
    #expect(
        try saved(config)["handoffs"] as? NSDictionary
            == ["discord": ["only": ["channels"]], "spotify": false, "music": 1])

    config.setHandoff(.discord, enabled: true)
    #expect(try saved(config)["handoffs"] as? NSDictionary == ["discord": true, "spotify": false, "music": 1])

    #expect(try load(json) == (try load(json)))
}

@Test func handoffsThatAreNotAnObjectAreSavedAsTheyWere() throws {
    let json = #"{"handoffs": "all"}"#
    var config = try load(json)
    #expect(config.handoffs.isEmpty)
    #expect(try problems(json).count == 1)
    #expect(try saved(config)["handoffs"] as? String == "all")

    config.setHandoff(.discord, enabled: true)
    #expect(try saved(config)["handoffs"] as? NSDictionary == ["discord": true])

    #expect(try load(json) == (try load(json)))
}

// MARK: All of them together

private let everySettingUnread = """
    {"defaultAction": {"type": "open"}, "promptModifier": "hyper", "stripTracking": "except-utm",
     "rules": {"work": []}, "pickerOrder": 3,
     "pickerOverrides": {"com.a": true, "com.b": "when-running"},
     "handoffs": {"discord": 1, "spotify": false}}
    """

@Test func fileOfSettingsThisBuildCannotReadIsSavedWithTheSameContents() throws {
    let first = try Config.load(from: Data(everySettingUnread.utf8))
    #expect(first.problems.count == 7)
    let written = try savedData(first.config)
    #expect(
        try #require(try JSONSerialization.jsonObject(with: written) as? NSDictionary)
            == (try object(everySettingUnread)))

    // The saved file reads the same way, says the same things and saves to the same bytes.
    let second = try Config.load(from: written)
    #expect(second.config == first.config)
    #expect(second.problems == first.problems)
    #expect(try savedData(second.config) == written)
}

@Test func settingThatWasNotReadCountsWhenComparingSettings() throws {
    // The app takes an outside edit when the file differs from memory. An edit from one value
    // this build cannot read to another has to count, or the next save writes the old one back.
    let base = try load(everySettingUnread)
    func edited(_ old: String, _ new: String) throws -> Config {
        let json = everySettingUnread.replacingOccurrences(of: old, with: new)
        #expect(json != everySettingUnread)
        return try load(json)
    }
    #expect(base != (try edited(#"{"type": "open"}"#, #"{"type": "open", "profile": "Work"}"#)))
    #expect(base != (try edited("hyper", "meh")))
    #expect(base != (try edited("except-utm", "except-fbclid")))
    #expect(base != (try edited(#"{"work": []}"#, #"{"home": []}"#)))
    #expect(base != (try edited(#""pickerOrder": 3"#, #""pickerOrder": 4"#)))
    #expect(base != (try edited("when-running", "when-installed")))
    #expect(base != (try edited(#""discord": 1"#, #""discord": 2"#)))

    // And a file that leaves the setting out is not the same as one that has it unread.
    #expect(try load(#"{"promptModifier": "hyper"}"#) != Config())
    #expect(try load(#"{"handoffs": {"discord": 1}}"#) != Config())
}

@Test func fileThisBuildReadsInFullKeepsNothingBesideItsSettings() throws {
    var config = Config()
    config.defaultAction = .open(Target(bundleID: "com.example.browser", profile: "Profile 1"))
    config.promptModifier = .option
    config.stripTracking = false
    config.rules = [Rule(name: "one", patterns: [URLPattern(value: "z.com")], action: .fallback)]
    config.pickerOverrides = ["com.example.browser#Profile 1": true, "com.example.other": false]
    config.pickerOrder = ["com.example.other", "com.example.browser"]
    config.handoffs = ["discord": true, "spotify": false]

    let reloaded = try Config.load(from: try savedData(config)).config
    #expect(reloaded.unreadSettings == UnreadSettings())
    #expect(reloaded.defaultActionAsRead == nil)
    #expect(reloaded == config)
}
