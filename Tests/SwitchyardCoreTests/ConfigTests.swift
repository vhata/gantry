import Foundation
import Testing

@testable import SwitchyardCore

private func p(_ kind: MatchKind, _ value: String) -> URLPattern { URLPattern(kind: kind, value: value) }

@Test func configRoundTripsAndToleratesMissingKeys() throws {
    var config = Config()
    config.defaultAction = .open(Target(bundleID: "b", profile: "Default"))
    config.rules = [Rule(name: "r", patterns: [p(.wildcard, "*.x.com")], sourceApps: ["s"], action: .prompt)]
    config.pickerOverrides = ["b#Default": true]
    let data = try JSONEncoder().encode(config)
    #expect(try JSONDecoder().decode(Config.self, from: data) == config)
    #expect(try JSONDecoder().decode(Config.self, from: Data("{}".utf8)) == Config())
}

@Test func fallbackActionRoundTripsAndUnknownTypesBecomePrompt() throws {
    let data = try JSONEncoder().encode(Action.fallback)
    #expect(String(decoding: data, as: UTF8.self) == #"{"type":"default"}"#)
    #expect(try JSONDecoder().decode(Action.self, from: data) == .fallback)
    #expect(try JSONDecoder().decode(Action.self, from: Data(#"{"type":"something-new"}"#.utf8)) == .prompt)
}
