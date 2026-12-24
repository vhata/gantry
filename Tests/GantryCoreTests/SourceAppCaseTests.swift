import Foundation
import Testing

@testable import GantryCore

private func u(_ s: String) -> URL { URL(string: s)! }

@Test func aRulesSourceAppMatchesWhateverItsCase() {
    let rule = Rule(name: "slack", sourceApps: ["com.tinyspeck.SlackMacGap"], action: .prompt)
    let link = u("https://example.com/")
    #expect(Matcher.matches(rule, url: link, sourceApp: "com.tinyspeck.slackmacgap"))
    #expect(Matcher.matches(rule, url: link, sourceApp: "COM.TINYSPECK.SLACKMACGAP"))
    #expect(Matcher.matches(rule, url: link, sourceApp: "com.tinyspeck.SlackMacGap"))
    #expect(!Matcher.matches(rule, url: link, sourceApp: "com.tinyspeck.slackmacgap.beta"))
    #expect(!Matcher.matches(rule, url: link, sourceApp: "com.apple.mail"))
    #expect(!Matcher.matches(rule, url: link, sourceApp: nil))
}

@Test func aRuleWithASourceAppInAnotherCaseDecidesWhereTheLinkGoes() {
    var config = Config()
    config.defaultAction = .open(Target(bundleID: "com.apple.Safari"))
    let work = Target(bundleID: "com.google.Chrome")
    config.rules = [Rule(name: "slack", sourceApps: ["COM.TINYSPECK.SLACKMACGAP"], action: .open(work))]
    let link = u("https://example.com/")
    #expect(Router.resolve(url: link, sourceApp: "com.tinyspeck.slackmacgap", config: config).action == .open(work))
    #expect(Router.resolve(url: link, sourceApp: "com.apple.mail", config: config).action == config.defaultAction)
    // The file keeps the spelling it was written with.
    #expect(config.rules[0].sourceApps == ["COM.TINYSPECK.SLACKMACGAP"])
}

@Test func aLinkFromTheHandoffAppInAnotherCaseIsNotHandedBackToIt() {
    var config = Config()
    config.setHandoff(.discord, enabled: true)
    let channel = u("https://discord.com/channels/1/2")
    #expect(Router.handoff(url: channel, sourceApp: "com.hnc.discord", config: config) == nil)
    #expect(Router.handoff(url: channel, sourceApp: "COM.HNC.DISCORDCANARY", config: config) == nil)
    #expect(Router.handoff(url: channel, sourceApp: "com.hnc.Discord", config: config) == nil)
    #expect(Router.handoff(url: channel, sourceApp: "com.hnc.discord.helper", config: config) != nil)
    #expect(Router.handoff(url: channel, sourceApp: "com.tinyspeck.slackmacgap", config: config) != nil)
}
