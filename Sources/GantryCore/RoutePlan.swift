import Foundation

enum DesktopRoute: Equatable, Sendable {
    case open(Handoff)
    case ask(DiscordPrompt)

    var app: HandoffApp {
        switch self {
        case .open(let handoff): return handoff.app
        case .ask: return .discord
        }
    }

    var handoff: Handoff? {
        if case .open(let handoff) = self { return handoff }
        return nil
    }
}

/// Everything decided about an incoming link before anything is launched.
public struct RoutePlan: Equatable, Sendable {
    /// The link as rules saw it and as a browser will be given it: the incoming link, minus its
    /// tracking parameters when that setting is on.
    public var url: URL
    /// Whether tracking parameters were taken off the incoming link to make `url`.
    public var removedTracking: Bool
    var desktop: DesktopRoute?
    public var discordPrompt: DiscordPrompt? {
        if case .ask(let prompt) = desktop { return prompt }
        return nil
    }
    /// The desktop app to try first, or nil. The caller checks that the app is installed and
    /// otherwise carries on with `resolution`.
    public var handoff: Handoff? { desktop?.handoff }
    /// Where the link goes when there is no handoff or its app is not installed.
    public var resolution: Resolution
}

/// The menu's one-time choice lives only for this run of Gantry. Settings previews use
/// Router.plan directly, so trying a URL there cannot spend the request.
public struct RoutingSession: Sendable {
    public var askForNextLink = false

    public init() {}

    /// Consume the request when the web link arrives, even if the picker is busy or the
    /// modifier is also held. Opening a local file leaves the request in place.
    public mutating func plan(
        for incoming: URL, sourceApp: String?, modifierHeld: Bool, config: Config
    ) -> RoutePlan {
        let scheme = incoming.scheme?.lowercased()
        let askOnce = askForNextLink && (scheme == "http" || scheme == "https")
        if askOnce { askForNextLink = false }
        return Router.plan(
            for: incoming, sourceApp: sourceApp, forcePrompt: askOnce || modifierHeld, config: config)
    }
}

extension Router {
    /// The one place that says what happens to a link, so that real routing and the tester in
    /// Settings cannot disagree. The order is fixed here:
    ///
    /// 1. Tracking parameters are removed, if `config.stripTracking` is on.
    /// 2. Everything after that sees only the cleaned link: rules are matched against it, a
    ///    handoff is built from it, and it is what gets opened. So a rule on
    ///    `utm_source=newsletter` matches nothing while stripping is on.
    /// 3. A handoff is offered under the conditions of `Router.handoff`.
    /// 4. `Router.resolve` decides the rest.
    ///
    /// Steps 3 and 4 both turn on which rule matches. The rules are walked once here and the
    /// answer given to both; calling `handoff` and `resolve` would walk them twice, which made a
    /// regex rule that ran out of time spend its budget, and write its log line, twice for one
    /// link.
    public static func plan(
        for incoming: URL, sourceApp: String?, forcePrompt: Bool = false, config: Config
    ) -> RoutePlan {
        let url = config.stripTracking ? URLCleaner.clean(incoming) : incoming
        let removedTracking = url != incoming
        if forcePrompt {
            return RoutePlan(
                url: url, removedTracking: removedTracking, desktop: nil,
                resolution: Resolution(action: .prompt, rule: nil))
        }
        let matched = firstMatchingRule(url: url, sourceApp: sourceApp, config: config)
        let desktop = matched == nil ? desktopRoute(url: url, sourceApp: sourceApp, config: config) : nil
        // If a specific Discord client is missing or fails, let the user pick a browser.
        // Opening another account automatically could expose a private link there.
        let fallback: Resolution
        if config.askForDiscordApp, desktop?.app == .discord {
            fallback = Resolution(action: .prompt, rule: nil)
        } else {
            fallback = resolution(matched: matched, config: config)
        }
        return RoutePlan(url: url, removedTracking: removedTracking, desktop: desktop, resolution: fallback)
    }
}
