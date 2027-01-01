import Foundation
import Testing

@testable import GantryCore

private func u(_ s: String) -> URL { URL(string: s)! }

private let work = Target(bundleID: "com.example.work")
private let home = Target(bundleID: "com.example.home")

private func config(stripTracking: Bool, rules: [Rule] = [], handoffs: [HandoffApp] = []) -> Config {
    var config = Config()
    config.defaultAction = .open(home)
    config.stripTracking = stripTracking
    config.rules = rules
    for app in handoffs { config.setHandoff(app, enabled: true) }
    return config
}

private let newsletterRule = Rule(
    name: "Newsletter", patterns: [URLPattern(kind: .contains, value: "utm_source=newsletter")],
    action: .open(work))

@Test func askForNextLinkOverridesASignInRuleOnce() {
    let link = u("https://login.example.com/start?state=a%2Bb&redirect_uri=https%3A%2F%2Fexample.com&utm_source=app")
    let rule = Rule(patterns: [URLPattern(kind: .domain, value: "example.com")], action: .open(work))
    let settings = config(stripTracking: true, rules: [rule])
    var session = RoutingSession()
    session.askForNextLink = true

    // A preview shows the usual rule without taking the script's turn.
    #expect(Router.plan(for: link, sourceApp: nil, config: settings).resolution.rule == rule)
    let first = session.plan(for: link, sourceApp: nil, modifierHeld: false, config: settings)
    #expect(first.resolution == Resolution(action: .prompt, rule: nil))
    #expect(
        first.url.absoluteString == "https://login.example.com/start?state=a%2Bb&redirect_uri=https%3A%2F%2Fexample.com"
    )
    #expect(!session.askForNextLink)

    let second = session.plan(for: link, sourceApp: nil, modifierHeld: false, config: settings)
    #expect(second.resolution == Resolution(action: .open(work), rule: rule))
}

@Test func askForNextLinkSkipsFilesAndOverridesOneDesktopHandoff() {
    let settings = config(stripTracking: false, handoffs: [.discord])
    var session = RoutingSession()
    session.askForNextLink = true
    let file = session.plan(for: u("file:///tmp/page.html"), sourceApp: nil, modifierHeld: false, config: settings)
    #expect(file.resolution.action == .open(home))
    #expect(session.askForNextLink)

    let link = u("https://discord.com/channels/1/2")
    let first = session.plan(for: link, sourceApp: "com.example.app", modifierHeld: false, config: settings)
    #expect(first.handoff == nil)
    #expect(first.resolution.action == .prompt)
    let second = session.plan(for: link, sourceApp: "com.example.app", modifierHeld: false, config: settings)
    #expect(second.handoff?.app == .discord)
}

@Test func askForNextLinkCanBeCancelledAndStillCountsWhenTheKeyIsHeld() {
    let settings = config(stripTracking: false)
    let link = u("HTTP://example.com/")
    var session = RoutingSession()
    session.askForNextLink = true
    session.askForNextLink = false
    let cancelled = session.plan(for: link, sourceApp: nil, modifierHeld: false, config: settings)
    #expect(cancelled.resolution.action == .open(home))

    session.askForNextLink = true
    let both = session.plan(for: link, sourceApp: nil, modifierHeld: true, config: settings)
    #expect(both.resolution.action == .prompt)
    #expect(!session.askForNextLink)
    let key = session.plan(for: link, sourceApp: nil, modifierHeld: true, config: settings)
    #expect(key.resolution.action == .prompt)
}

@Test func rulesSeeTheLinkAfterTrackingParametersAreRemoved() {
    let link = u("https://example.com/post?id=7&utm_source=newsletter")
    let plan = Router.plan(
        for: link, sourceApp: nil, config: config(stripTracking: true, rules: [newsletterRule]))
    #expect(plan.resolution == Resolution(action: .open(home), rule: nil))
    #expect(plan.url == u("https://example.com/post?id=7"))
    #expect(plan.removedTracking)
    #expect(plan.handoff == nil)
}

@Test func rulesSeeTrackingParametersWhenTheyAreKept() {
    let link = u("https://example.com/post?id=7&utm_source=newsletter")
    let plan = Router.plan(
        for: link, sourceApp: nil, config: config(stripTracking: false, rules: [newsletterRule]))
    #expect(plan.resolution == Resolution(action: .open(work), rule: newsletterRule))
    #expect(plan.url == link)
    #expect(!plan.removedTracking)
}

@Test func aLinkWithNothingToRemoveIsOpenedAsItArrived() {
    let link = u("https://example.com/post?id=7#top")
    let plan = Router.plan(for: link, sourceApp: nil, config: config(stripTracking: true))
    #expect(plan.url == link)
    #expect(!plan.removedTracking)
    #expect(plan.resolution == Resolution(action: .open(home), rule: nil))
}

@Test func aRuleOnTheRestOfTheLinkStillMatchesAfterCleaning() {
    let rule = Rule(name: "Posts", patterns: [URLPattern(kind: .contains, value: "/post")], action: .open(work))
    let plan = Router.plan(
        for: u("https://example.com/post?fbclid=abc"), sourceApp: nil,
        config: config(stripTracking: true, rules: [rule]))
    #expect(plan.resolution == Resolution(action: .open(work), rule: rule))
    #expect(plan.url == u("https://example.com/post"))
    #expect(plan.removedTracking)
}

@Test func theHandoffIsBuiltFromTheCleanedLink() {
    let link = u("https://music.apple.com/us/album/x/123?i=456&utm_source=newsletter")
    let stripped = Router.plan(
        for: link, sourceApp: nil, config: config(stripTracking: true, handoffs: [.appleMusic]))
    #expect(stripped.handoff?.url == u("music://music.apple.com/us/album/x/123?i=456"))
    #expect(stripped.url == u("https://music.apple.com/us/album/x/123?i=456"))
    // The resolution is still there for when the app turns out not to be installed.
    #expect(stripped.resolution == Resolution(action: .open(home), rule: nil))

    let kept = Router.plan(
        for: link, sourceApp: nil, config: config(stripTracking: false, handoffs: [.appleMusic]))
    #expect(kept.handoff?.url == u("music://music.apple.com/us/album/x/123?i=456&utm_source=newsletter"))
}

@Test func aRuleThatOnlyMatchesTrackingParametersDoesNotBlockAHandoff() {
    // With stripping on, the rule never sees `utm_source`, so no rule matches and the handoff
    // applies. With stripping off, the rule matches and wins.
    let link = u("https://discord.com/channels/1/2?utm_source=newsletter")
    let stripped = Router.plan(
        for: link, sourceApp: nil,
        config: config(stripTracking: true, rules: [newsletterRule], handoffs: [.discord]))
    #expect(stripped.handoff?.app == .discord)
    #expect(stripped.resolution.rule == nil)

    let kept = Router.plan(
        for: link, sourceApp: nil,
        config: config(stripTracking: false, rules: [newsletterRule], handoffs: [.discord]))
    #expect(kept.handoff == nil)
    #expect(kept.resolution == Resolution(action: .open(work), rule: newsletterRule))
}

@Test func handoffPrecedenceIsWhatRouterHandoffSays() {
    let link = u("https://discord.com/channels/1/2")
    let on = config(stripTracking: true, handoffs: [.discord])

    // Switched on, no rule: handed off.
    #expect(Router.plan(for: link, sourceApp: nil, config: on).handoff?.url == u("discord://-/channels/1/2"))
    // Switched off: not handed off.
    #expect(Router.plan(for: link, sourceApp: nil, config: config(stripTracking: true)).handoff == nil)
    // The "always ask" key beats the handoff and every rule.
    let forced = Router.plan(for: link, sourceApp: nil, forcePrompt: true, config: on)
    #expect(forced.handoff == nil)
    #expect(forced.resolution == Resolution(action: .prompt, rule: nil))
    // A link clicked in the app itself is not handed back to it.
    #expect(Router.plan(for: link, sourceApp: "com.hnc.Discord", config: on).handoff == nil)
    // A matching rule wins, even one that only defers to the default.
    let rule = Rule(name: "Keep", patterns: [URLPattern(kind: .domain, value: "discord.com")], action: .fallback)
    let ruled = Router.plan(
        for: link, sourceApp: nil, config: config(stripTracking: true, rules: [rule], handoffs: [.discord]))
    #expect(ruled.handoff == nil)
    #expect(ruled.resolution == Resolution(action: .open(home), rule: rule))
}

@Test func thePlanAgreesWithTheStepsItCombines() {
    let rule = Rule(
        name: "From Slack", patterns: [URLPattern(kind: .domain, value: "example.com")],
        sourceApps: ["com.tinyspeck.slackmacgap"], action: .open(work))
    let links = [
        "https://example.com/?utm_medium=email", "https://open.spotify.com/track/abc?gclid=1",
        "https://other.example/", "file:///tmp/page.html?utm_source=x",
    ]
    for strip in [true, false] {
        for source in [nil, "com.tinyspeck.slackmacgap", "com.spotify.client"] {
            for force in [true, false] {
                for link in links.map(u) {
                    let config = config(stripTracking: strip, rules: [rule], handoffs: [.spotify])
                    let cleaned = strip ? URLCleaner.clean(link) : link
                    let plan = Router.plan(for: link, sourceApp: source, forcePrompt: force, config: config)
                    #expect(plan.url == cleaned)
                    #expect(
                        plan.handoff
                            == Router.handoff(url: cleaned, sourceApp: source, forcePrompt: force, config: config))
                    #expect(
                        plan.resolution
                            == Router.resolve(url: cleaned, sourceApp: source, forcePrompt: force, config: config))
                }
            }
        }
    }
}

/// A regex that backtracks catastrophically on a host with no dots, with a domain of the test's
/// own so that the count of its slow searches belongs to that test alone.
private func slowPattern(_ domain: String) -> String {
    #"^https://(\w+\.?)+\."# + domain + #"\.example\.com/"#
}

private let slowLink = u("https://" + String(repeating: "a", count: 65) + "/path?token=secret")

/// `plan` used to ask `handoff` and then `resolve`, and each walked the rules, so a regex rule
/// that ran out of time did so twice for one link.
@Test func aPlanTriesEachRuleOnceForALink() {
    let pattern = slowPattern("plan-once")
    var config = Config()
    config.defaultAction = .prompt
    config.stripTracking = true
    config.rules = [Rule(patterns: [URLPattern(kind: .regex, value: pattern)], action: .prompt)]
    let plan = Router.plan(for: slowLink, sourceApp: nil, config: config)
    #expect(plan.resolution == Resolution(action: .prompt, rule: nil))
    #expect(SlowPatterns.shared.timesOverBudget(pattern) == 1)
}

@Test func aPlanTriesEachRuleOnceWhenTrackingParametersAreRemoved() {
    let pattern = slowPattern("plan-cleaned")
    let rule = Rule(patterns: [URLPattern(kind: .regex, value: pattern)], action: .open(work))
    let link = u(slowLink.absoluteString + "&utm_source=newsletter")
    let plan = Router.plan(for: link, sourceApp: nil, config: config(stripTracking: true, rules: [rule]))
    #expect(plan.removedTracking)
    #expect(SlowPatterns.shared.timesOverBudget(pattern) == 1)
}

@Test func aForcedPickerTriesNoRules() {
    let pattern = slowPattern("plan-forced")
    let rule = Rule(patterns: [URLPattern(kind: .regex, value: pattern)], action: .open(work))
    let plan = Router.plan(
        for: slowLink, sourceApp: nil, forcePrompt: true, config: config(stripTracking: false, rules: [rule]))
    #expect(plan.resolution == Resolution(action: .prompt, rule: nil))
    #expect(plan.handoff == nil)
    #expect(SlowPatterns.shared.timesOverBudget(pattern) == 0)
}
