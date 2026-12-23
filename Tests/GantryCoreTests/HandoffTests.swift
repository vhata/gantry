import Foundation
import Testing

@testable import GantryCore

private func u(_ s: String) -> URL { URL(string: s)! }
private func rewritten(_ s: String) -> String? { HandoffRewriter.handoff(for: u(s))?.url.absoluteString }

@Test func discordChannelLinksAreRewritten() {
    #expect(rewritten("https://discord.com/channels/111/222/333") == "discord://-/channels/111/222/333")
    #expect(rewritten("https://discord.com/channels/111/222") == "discord://-/channels/111/222")
    #expect(rewritten("https://discord.com/channels/111") == "discord://-/channels/111")
    #expect(rewritten("https://discord.com/channels/@me") == "discord://-/channels/@me")
    #expect(rewritten("https://discord.com/channels/@me/444") == "discord://-/channels/@me/444")
    #expect(rewritten("https://discord.com/channels/111/222/") == "discord://-/channels/111/222")
    #expect(rewritten("http://www.discordapp.com/channels/111/222?x=1#y") == "discord://-/channels/111/222")
    #expect(rewritten("https://PTB.Discord.com/channels/111/222") == "discord://-/channels/111/222")

    let stable = HandoffRewriter.handoff(for: u("https://discord.com/channels/1/2"))
    #expect(stable?.app == .discord)
    #expect(stable?.bundleIDs == ["com.hnc.Discord", "com.hnc.DiscordCanary"])
    let canary = HandoffRewriter.handoff(for: u("https://canary.discord.com/channels/1/2"))
    #expect(canary?.bundleIDs == ["com.hnc.DiscordCanary", "com.hnc.Discord"])
}

@Test func otherDiscordLinksStayInTheBrowser() {
    for link in [
        "https://discord.com/", "https://discord.com/nitro", "https://discord.com/download",
        "https://discord.com/invite/abcdef", "https://discord.gg/abcdef", "https://discord.com/login",
        "https://discord.com/developers/applications", "https://discord.com/channels",
        "https://discord.com/channels/abc/222", "https://discord.com/channels/111/222/333/444",
        "https://discord.com/channels/@me/@me", "https://discord.com/channels/111/../../nitro",
        "https://discord.com/channels/111/22%32", "https://support.discord.com/channels/111/222",
        "https://notdiscord.com/channels/111/222", "https://discord.com.evil.example/channels/111/222",
        "https://user@discord.com/channels/111/222", "https://discord.com:8443/channels/111/222",
        "https://cdn.discordapp.com/attachments/1/2/a.png",
    ] {
        #expect(rewritten(link) == nil, "\(link)")
    }
}

@Test func spotifyContentLinksAreRewritten() {
    let id = "6rqhFgbbKwnb9MLmUQDhG6"
    #expect(rewritten("https://open.spotify.com/track/\(id)") == "spotify:track:\(id)")
    #expect(rewritten("https://open.spotify.com/track/\(id)?si=abc123") == "spotify:track:\(id)")
    #expect(rewritten("https://open.spotify.com/intl-de/album/\(id)") == "spotify:album:\(id)")
    #expect(rewritten("https://open.spotify.com/artist/\(id)/") == "spotify:artist:\(id)")
    #expect(rewritten("https://open.spotify.com/playlist/\(id)") == "spotify:playlist:\(id)")
    #expect(rewritten("https://open.spotify.com/show/\(id)") == "spotify:show:\(id)")
    #expect(rewritten("https://open.spotify.com/episode/\(id)") == "spotify:episode:\(id)")
    #expect(
        HandoffRewriter.handoff(for: u("https://open.spotify.com/track/\(id)"))?.bundleIDs == ["com.spotify.client"])
}

@Test func otherSpotifyLinksStayInTheBrowser() {
    for link in [
        "https://open.spotify.com/", "https://open.spotify.com/search/abba", "https://open.spotify.com/track",
        "https://open.spotify.com/track/abc/def", "https://open.spotify.com/track/ab:cd",
        "https://open.spotify.com/track/ab%3Acd", "https://open.spotify.com/user/someone",
        "https://open.spotify.com/user/someone/playlist/abc", "https://open.spotify.com/embed/track/abc",
        "https://open.spotify.com/genre/abc", "https://open.spotify.com/intl-de",
        "https://www.spotify.com/account/overview/", "https://accounts.spotify.com/en/login",
        "https://spotify.com/track/abc", "https://spotify.link/abc", "https://developer.spotify.com/track/abc",
    ] {
        #expect(rewritten(link) == nil, "\(link)")
    }
}

@Test func appleMusicContentLinksAreRewritten() {
    #expect(
        rewritten("https://music.apple.com/us/album/1989-taylors-version/1708308989")
            == "music://music.apple.com/us/album/1989-taylors-version/1708308989")
    #expect(
        rewritten("https://music.apple.com/gb/album/abbey-road/1441164426?i=1441164589")
            == "music://music.apple.com/gb/album/abbey-road/1441164426?i=1441164589")
    #expect(
        rewritten("https://music.apple.com/us/playlist/todays-hits/pl.f4d106fed2bd41149aaacabb233eb5eb")
            == "music://music.apple.com/us/playlist/todays-hits/pl.f4d106fed2bd41149aaacabb233eb5eb")
    #expect(
        rewritten("https://music.apple.com/us/artist/the-beatles/136975")
            == "music://music.apple.com/us/artist/the-beatles/136975")
    #expect(rewritten("https://music.apple.com/us/song/1441164589") == "music://music.apple.com/us/song/1441164589")
    #expect(
        rewritten("https://music.apple.com/fr/album/caf%C3%A9/123")
            == "music://music.apple.com/fr/album/caf%C3%A9/123")
    #expect(
        HandoffRewriter.handoff(for: u("https://music.apple.com/us/song/1"))?.bundleIDs == ["com.apple.Music"])
}

@Test func otherAppleMusicLinksStayInTheBrowser() {
    for link in [
        "https://music.apple.com/", "https://music.apple.com/us/browse", "https://music.apple.com/subscribe",
        "https://music.apple.com/us/subscribe", "https://music.apple.com/account/settings",
        "https://music.apple.com/us/album", "https://music.apple.com/album/abbey-road/1441164426",
        "https://music.apple.com/us/album/a/b/c", "https://music.apple.com/library/playlist/p.abc",
        "https://music.apple.com/usa/album/abbey-road/1", "https://www.apple.com/apple-music/",
        "https://itunes.apple.com/us/album/abbey-road/1441164426", "https://geo.music.apple.com/us/album/a/1",
        "https://podcasts.apple.com/us/podcast/x/id1",
    ] {
        #expect(rewritten(link) == nil, "\(link)")
    }
}

@Test func appStoreAppLinksAreRewritten() {
    #expect(
        rewritten("https://apps.apple.com/us/app/xcode/id497799835?mt=12")
            == "macappstore://apps.apple.com/us/app/xcode/id497799835?mt=12")
    #expect(
        rewritten("https://apps.apple.com/app/xcode/id497799835")
            == "macappstore://apps.apple.com/app/xcode/id497799835")
    #expect(rewritten("https://apps.apple.com/app/id497799835") == "macappstore://apps.apple.com/app/id497799835")
    #expect(rewritten("https://apps.apple.com/gb/app/id497799835") == "macappstore://apps.apple.com/gb/app/id497799835")
    #expect(
        HandoffRewriter.handoff(for: u("https://apps.apple.com/app/id1"))?.bundleIDs == ["com.apple.AppStore"])
}

@Test func otherAppStoreLinksStayInTheBrowser() {
    for link in [
        "https://apps.apple.com/", "https://apps.apple.com/us/developer/apple/id284417353",
        "https://apps.apple.com/us/story/id1", "https://apps.apple.com/us/app/xcode",
        "https://apps.apple.com/us/app/xcode/497799835", "https://apps.apple.com/us/app/xcode/id",
        "https://apps.apple.com/us/app/xcode/idabc", "https://apps.apple.com/us/app/a/b/id1",
        "https://apps.apple.com/us/app-bundle/x/id1", "https://apps.apple.com/account/subscriptions",
        "https://www.apple.com/app-store/", "https://itunes.apple.com/us/app/xcode/id497799835?mt=12",
        "https://developer.apple.com/app-store/", "https://appstoreconnect.apple.com/apps",
    ] {
        #expect(rewritten(link) == nil, "\(link)")
    }
}

@Test func onlyWebLinksAreHandedOff() {
    #expect(rewritten("file:///channels/111/222") == nil)
    #expect(rewritten("ftp://discord.com/channels/111/222") == nil)
    #expect(rewritten("https://example.com/channels/111/222") == nil)
    #expect(rewritten("https://example.com/?u=https://open.spotify.com/track/abc") == nil)
}

@Test func handoffsAreOffUntilSwitchedOn() {
    let track = u("https://open.spotify.com/track/abc")
    var config = Config()
    for app in HandoffApp.allCases { #expect(!config.isHandoffEnabled(app)) }
    #expect(Router.handoff(url: track, sourceApp: nil, config: config) == nil)

    config.setHandoff(.spotify, enabled: true)
    #expect(Router.handoff(url: track, sourceApp: nil, config: config)?.url == u("spotify:track:abc"))
    // Each handoff has its own switch.
    #expect(Router.handoff(url: u("https://discord.com/channels/1/2"), sourceApp: nil, config: config) == nil)

    config.setHandoff(.spotify, enabled: false)
    #expect(Router.handoff(url: track, sourceApp: nil, config: config) == nil)
}

@Test func rulesAndTheForcedPickerBeatHandoffs() {
    let track = u("https://open.spotify.com/track/abc")
    var config = Config()
    config.setHandoff(.spotify, enabled: true)
    config.setHandoff(.discord, enabled: true)

    #expect(Router.handoff(url: track, sourceApp: nil, forcePrompt: true, config: config) == nil)

    config.rules = [
        Rule(patterns: [URLPattern(kind: .domain, value: "spotify.com")], action: .open(Target(bundleID: "firefox")))
    ]
    #expect(Router.handoff(url: track, sourceApp: nil, config: config) == nil)
    // A rule that only sends the link to the default action still counts as a match.
    config.rules[0].action = .fallback
    #expect(Router.handoff(url: track, sourceApp: nil, config: config) == nil)
    // Rules that do not match leave the handoff alone: disabled, another site, another source app.
    config.rules[0].enabled = false
    #expect(Router.handoff(url: track, sourceApp: nil, config: config) != nil)
    config.rules = [
        Rule(patterns: [URLPattern(kind: .domain, value: "github.com")], action: .prompt),
        Rule(sourceApps: ["com.tinyspeck.slackmacgap"], action: .prompt),
    ]
    #expect(Router.handoff(url: track, sourceApp: "com.apple.mail", config: config) != nil)
    #expect(Router.handoff(url: track, sourceApp: "com.tinyspeck.slackmacgap", config: config) == nil)
}

@Test func linksAreNotHandedBackToTheAppThatSentThem() {
    let channel = u("https://discord.com/channels/1/2")
    var config = Config()
    config.setHandoff(.discord, enabled: true)
    #expect(Router.handoff(url: channel, sourceApp: "com.hnc.Discord", config: config) == nil)
    #expect(Router.handoff(url: channel, sourceApp: "com.hnc.DiscordCanary", config: config) == nil)
    #expect(Router.handoff(url: channel, sourceApp: "com.tinyspeck.slackmacgap", config: config) != nil)
}

@Test func handoffSettingsRoundTripAndOldFilesStillLoad() throws {
    var config = Config()
    config.setHandoff(.appleMusic, enabled: true)
    config.setHandoff(.appStore, enabled: false)
    let data = try JSONEncoder().encode(config)
    let decoded = try JSONDecoder().decode(Config.self, from: data)
    #expect(decoded == config)
    #expect(decoded.isHandoffEnabled(.appleMusic))
    #expect(!decoded.isHandoffEnabled(.appStore))

    // A file written before handoffs existed.
    let old = try JSONDecoder().decode(Config.self, from: Data(#"{"stripTracking":false,"rules":[]}"#.utf8))
    #expect(old.handoffs.isEmpty)
    #expect(!old.isHandoffEnabled(.discord))
    // A key from a newer version is kept rather than making the file unreadable.
    let newer = try JSONDecoder().decode(Config.self, from: Data(#"{"handoffs":{"zoom":true,"spotify":true}}"#.utf8))
    #expect(newer.isHandoffEnabled(.spotify))
    #expect(newer.handoffs["zoom"] == true)
}
