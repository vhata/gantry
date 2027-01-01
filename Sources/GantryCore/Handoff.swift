import Foundation

/// A desktop app that can take over web links for its own service.
public enum HandoffApp: String, CaseIterable, Sendable {
    case discord, spotify, appleMusic, appStore, whatsApp

    public var title: String {
        switch self {
        case .discord: return "Discord"
        case .spotify: return "Spotify"
        case .appleMusic: return "Music"
        case .appStore: return "App Store"
        case .whatsApp: return "WhatsApp"
        }
    }

    /// The links this handoff takes, for Settings.
    public var summary: String {
        switch self {
        case .discord: return "discord.com/channels/… links to servers, channels and messages"
        case .spotify: return "open.spotify.com tracks, albums, artists, playlists, shows and episodes"
        case .appleMusic: return "music.apple.com albums, playlists, artists, songs, stations and videos"
        case .appStore: return "apps.apple.com app pages"
        case .whatsApp: return "wa.me and api.whatsapp.com links that start a chat with a phone number"
        }
    }

    /// Bundle IDs that can take the link, in order of preference.
    public var bundleIDs: [String] {
        switch self {
        case .discord: return DiscordClient.allCases.map(\.bundleID)
        case .spotify: return ["com.spotify.client"]
        case .appleMusic: return ["com.apple.Music"]
        case .appStore: return ["com.apple.AppStore"]
        case .whatsApp: return ["net.whatsapp.WhatsApp"]
        }
    }
}

/// A web link rewritten into the form its desktop app opens.
public struct Handoff: Equatable, Sendable {
    public var app: HandoffApp
    /// The link in the app's own URL scheme.
    public var url: URL
    /// Apps to try, first installed one wins. Usually `app.bundleIDs`.
    public var bundleIDs: [String]
    /// Only the validated server segment of a Discord link. DMs have no server.
    var discordServerID: String?
}

extension DiscordClient {
    public var title: String { self == .discord ? "Discord" : "Discord Canary" }
    public var bundleID: String { self == .discord ? "com.hnc.Discord" : "com.hnc.DiscordCanary" }
}

/// Keep the rewritten address separate from the web link offered to browsers and copied by ⌘C.
public struct DiscordPrompt: Equatable, Sendable {
    public let url: URL
    public let serverID: String?

    public func handoff(to client: DiscordClient) -> Handoff {
        Handoff(app: .discord, url: url, bundleIDs: [client.bundleID], discordServerID: serverID)
    }

    /// Another picker may already have saved this server while this link was queued.
    public func canRemember(in config: Config) -> Bool {
        guard let serverID else { return false }
        return config.isHandoffEnabled(.discord) && config.askForDiscordApp && config.discordServers[serverID] == nil
    }

    /// Called after a successful launch. An edit made while the picker was open wins.
    public func remember(_ client: DiscordClient, in config: inout Config) {
        guard let serverID, canRemember(in: config) else { return }
        config.discordServers[serverID] = client
    }
}

public enum HandoffRewriter {
    /// The handoff for a web link, or nil when no app is known to open that shape of link.
    /// Says nothing about whether the handoff is switched on or the app is installed.
    public static func handoff(for url: URL) -> Handoff? {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
            url.user == nil, url.port == nil,
            // `url.host` is decoded and has its brackets removed: "disc%6Frd.com" and
            // "[discord.com]" would both read as discord.com.
            !URLText(url.absoluteString).hostNamesNoSite,
            var host = url.host?.lowercased(),
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        else { return nil }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        // Percent-encoded as it arrived, so nothing is decoded and re-encoded on the way through.
        let segments = components.percentEncodedPath.split(separator: "/").map(String.init)

        switch host {
        case "discord.com", "discordapp.com", "ptb.discord.com", "canary.discord.com":
            return discord(segments, canary: host == "canary.discord.com")
        case "open.spotify.com":
            return spotify(segments)
        case "music.apple.com":
            return appleMusic(segments, query: components.percentEncodedQuery)
        case "apps.apple.com":
            return appStore(segments, query: components.percentEncodedQuery)
        case "wa.me":
            guard segments.count == 1 else { return nil }
            return whatsApp(number: segments[0].removingPercentEncoding, components)
        case "api.whatsapp.com":
            guard segments == ["send"] else { return nil }
            let phones = components.queryItems?.filter { $0.name == "phone" } ?? []
            guard phones.count == 1 else { return nil }
            return whatsApp(number: phones[0].value, components)
        default:
            return nil
        }
    }

    // MARK: Discord

    /// `/channels/@me`, `/channels/@me/<dm>`, `/channels/<server>`, `/channels/<server>/<channel>`
    /// and `/channels/<server>/<channel>/<message>` become `discord://-/channels/…`. The desktop
    /// client reads only the path of a `discord:` URL and navigates to it, so the host is a
    /// placeholder. Invites, marketing pages, the developer portal and so on stay in the browser.
    private static func discord(_ segments: [String], canary: Bool) -> Handoff? {
        guard segments.count >= 2, segments.count <= 4, segments[0] == "channels",
            segments[1] == "@me" || DiscordClient.isSnowflake(segments[1]),
            segments.dropFirst(2).allSatisfy(DiscordClient.isSnowflake),
            let url = URL(string: "discord://-/" + segments.joined(separator: "/"))
        else { return nil }
        let ids = HandoffApp.discord.bundleIDs
        return Handoff(
            app: .discord, url: url, bundleIDs: canary ? Array(ids.reversed()) : ids,
            discordServerID: segments[1] == "@me" ? nil : segments[1])
    }

    // MARK: Spotify

    private static let spotifyKinds: Set<String> = ["track", "album", "artist", "playlist", "show", "episode"]

    /// `/track/<id>` (optionally under a locale prefix such as `/intl-de`) becomes
    /// `spotify:track:<id>`. Account pages, search, embeds and user profiles stay in the browser.
    private static func spotify(_ segments: [String]) -> Handoff? {
        var segments = segments
        if let first = segments.first, first.hasPrefix("intl-") { segments.removeFirst() }
        guard segments.count == 2, spotifyKinds.contains(segments[0]),
            !segments[1].isEmpty, segments[1].allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }),
            let url = URL(string: "spotify:\(segments[0]):\(segments[1])")
        else { return nil }
        return Handoff(app: .spotify, url: url, bundleIDs: HandoffApp.spotify.bundleIDs)
    }

    // MARK: Apple Music

    private static let appleMusicKinds: Set<String> = [
        "album", "playlist", "artist", "song", "station", "music-video",
    ]

    /// `/<storefront>/<kind>/…` keeps its host, path and query and swaps the scheme for `music`.
    /// The query matters: `?i=<id>` picks a song within an album. Subscription, account and
    /// other pages stay in the browser.
    private static func appleMusic(_ segments: [String], query: String?) -> Handoff? {
        guard segments.count >= 3, segments.count <= 4, isStorefront(segments[0]),
            appleMusicKinds.contains(segments[1]),
            let url = rebuilt(scheme: "music", host: "music.apple.com", segments: segments, query: query)
        else { return nil }
        return Handoff(app: .appleMusic, url: url, bundleIDs: HandoffApp.appleMusic.bundleIDs)
    }

    // MARK: App Store

    /// `/app/id<digits>`, with an optional storefront before and an optional name between, keeps
    /// its host, path and query and swaps the scheme for `macappstore`. Developer pages, stories
    /// and everything else stay in the browser.
    private static func appStore(_ segments: [String], query: String?) -> Handoff? {
        var rest = segments[...]
        if let first = rest.first, isStorefront(first) { rest = rest.dropFirst() }
        guard rest.first == "app", rest.count == 2 || rest.count == 3, let last = rest.last,
            last.hasPrefix("id"), last.count > 2, last.dropFirst(2).allSatisfy({ $0.isASCII && $0.isNumber }),
            let url = rebuilt(scheme: "macappstore", host: "apps.apple.com", segments: segments, query: query)
        else { return nil }
        return Handoff(app: .appStore, url: url, bundleIDs: HandoffApp.appStore.bundleIDs)
    }

    // MARK: WhatsApp

    /// `wa.me/<number>` and `api.whatsapp.com/send?phone=<number>` become
    /// `whatsapp://send?phone=<digits>`, with `text` carried over as it was encoded and every
    /// other parameter dropped. The number may be written with a leading `+`, spaces and dashes.
    /// Links without a usable number stay in the browser, and so do short links
    /// (`wa.me/message/…`), QR codes, group invites and channels, which have no documented form
    /// in the `whatsapp:` scheme.
    private static func whatsApp(number: String?, _ components: URLComponents) -> Handoff? {
        guard var number = number?.trimmingCharacters(in: .whitespaces) else { return nil }
        if number.hasPrefix("+") { number.removeFirst() }
        number.removeAll { $0 == " " || $0 == "-" }
        // International numbers run to 15 digits; anything very short is not one.
        guard (7...15).contains(number.count), number.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }

        let texts = components.percentEncodedQueryItems?.filter { $0.name == "text" } ?? []
        guard texts.count <= 1 else { return nil }
        var link = "whatsapp://send?phone=\(number)"
        if let text = texts.first?.value, !text.isEmpty { link += "&text=\(text)" }
        guard let url = URL(string: link) else { return nil }
        return Handoff(app: .whatsApp, url: url, bundleIDs: HandoffApp.whatsApp.bundleIDs)
    }

    // MARK: Shared

    private static func isStorefront(_ s: String) -> Bool {
        s.count == 2 && s.allSatisfy { $0.isASCII && $0.isLetter }
    }

    private static func rebuilt(scheme: String, host: String, segments: [String], query: String?) -> URL? {
        var components = URLComponents()
        components.scheme = scheme
        components.host = host
        components.percentEncodedPath = "/" + segments.joined(separator: "/")
        if let query, !query.isEmpty { components.percentEncodedQuery = query }
        return components.url
    }
}

extension Config {
    /// Handoffs are off until switched on in Settings.
    public func isHandoffEnabled(_ app: HandoffApp) -> Bool { handoffs[app.rawValue] ?? false }

    public mutating func setHandoff(_ app: HandoffApp, enabled: Bool) { handoffs[app.rawValue] = enabled }
}

extension Router {
    /// The handoff to try before `resolve`, or nil. A handoff applies only when the picker is not
    /// being forced, no rule matches the link (a matching rule wins, whatever its action), the
    /// handoff is switched on, and the link did not come from the app it would be handed to.
    /// The caller checks that the app is installed and otherwise carries on with `resolve`.
    public static func handoff(url: URL, sourceApp: String?, forcePrompt: Bool = false, config: Config) -> Handoff? {
        guard !forcePrompt, firstMatchingRule(url: url, sourceApp: sourceApp, config: config) == nil else {
            return nil
        }
        return desktopRoute(url: url, sourceApp: sourceApp, config: config)?.handoff
    }

    /// Called only when the picker is not forced and no rule has claimed the link.
    static func desktopRoute(url: URL, sourceApp: String?, config: Config) -> DesktopRoute? {
        guard let handoff = HandoffRewriter.handoff(for: url), config.isHandoffEnabled(handoff.app) else {
            return nil
        }
        // An app that sends out one of its own links wants a browser; sending it back would loop.
        if let sourceApp, BundleID.contains(sourceApp, in: handoff.app.bundleIDs) { return nil }
        guard handoff.app == .discord, config.askForDiscordApp else { return .open(handoff) }
        let prompt = DiscordPrompt(url: handoff.url, serverID: handoff.discordServerID)
        // Only an explicit Canary host puts Canary first in the rewriter's list.
        if let first = handoff.bundleIDs.first, BundleID.same(first, DiscordClient.canary.bundleID) {
            return .open(prompt.handoff(to: .canary))
        }
        if let server = prompt.serverID, let client = config.discordServers[server] {
            return .open(prompt.handoff(to: client))
        }
        return .ask(prompt)
    }
}
