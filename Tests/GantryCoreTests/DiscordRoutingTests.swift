import Foundation
import Testing

@testable import GantryCore

struct DiscordRoutingTests {
    private let browser = Action.open(Target(bundleID: "org.example.browser"))

    private var settings: Config {
        var config = Config()
        config.defaultAction = browser
        config.setHandoff(.discord, enabled: true)
        config.askForDiscordApp = true
        return config
    }

    private func plan(_ address: String, _ config: Config, source: String? = nil) -> RoutePlan {
        Router.plan(for: URL(string: "https://" + address)!, sourceApp: source, config: config)
    }

    @Test func unknownServerOffersBothClientsAndTheCleanedWebLink() throws {
        let config = settings
        let route = plan("discord.com/channels/12/34/56?utm_source=test&keep=1#part", config)
        #expect(route.url.absoluteString == "https://discord.com/channels/12/34/56?keep=1#part")
        #expect(route.removedTracking)
        #expect(route.handoff == nil)
        #expect(route.resolution.action == .prompt)
        let prompt = try #require(route.discordPrompt)
        #expect(prompt.serverID == "12")
        #expect(prompt.canRemember(in: config))
        #expect(prompt.handoff(to: .discord).bundleIDs == ["com.hnc.Discord"])
        #expect(prompt.handoff(to: .canary).bundleIDs == ["com.hnc.DiscordCanary"])
        #expect(prompt.url.absoluteString == "discord://-/channels/12/34/56")
        #expect(Router.handoff(url: route.url, sourceApp: nil, config: config) == nil)
    }

    @Test func rememberedAppAppliesToOneServerAcrossChannelsAndAliases() throws {
        for client in DiscordClient.allCases {
            var config = settings
            let prompt = try #require(plan("discord.com/channels/12", config).discordPrompt)
            prompt.remember(client, in: &config)
            let reloaded = try Config.load(from: JSONEncoder().encode(config)).config
            for host in ["discord.com", "discordapp.com", "www.discord.com", "ptb.discord.com"] {
                let next = plan(host + "/channels/12/99/42", reloaded)
                #expect(next.discordPrompt == nil)
                #expect(next.handoff?.bundleIDs == [client.bundleID])
                #expect(next.handoff?.url.absoluteString == "discord://-/channels/12/99/42")
                #expect(next.resolution.action == .prompt)
            }
            #expect(plan("discord.com/channels/99/12", reloaded).discordPrompt?.serverID == "99")
            config.discordServers.removeValue(forKey: "12")
            #expect(plan("discord.com/channels/12/99", config).discordPrompt != nil)
        }
    }

    @Test func explicitCanaryWinsEvenOverRememberedDiscord() {
        var config = settings
        config.discordServers = ["12": .discord]
        for path in ["12/34", "88", "@me/34"] {
            let route = plan("CANARY.discord.com/channels/" + path, config)
            #expect(route.discordPrompt == nil)
            #expect(route.handoff?.bundleIDs == ["com.hnc.DiscordCanary"])
            #expect(route.resolution.action == .prompt)
        }
    }

    @Test func directMessagesNeverBorrowOrSaveAServerChoice() throws {
        var config = settings
        config.discordServers = ["12": .canary]
        for path in ["@me", "@me/12", "@me/12/34"] {
            let prompt = try #require(plan("discord.com/channels/" + path, config).discordPrompt)
            #expect(prompt.serverID == nil)
            #expect(!prompt.canRemember(in: config))
            prompt.remember(.discord, in: &config)
            #expect(config.discordServers == ["12": .canary])
        }
    }

    @Test func websitesInvitesAndInvalidChannelsKeepBrowserRouting() {
        for link in [
            "discord.com/developers/applications", "discord.com/download", "discord.com/blog",
            "canary.discord.com/login", "discord.gg/abc", "discord.com/invite/abc",
            "discord.com/channels/12/not-a-channel", "discord.com/channels/123456789012345678901",
            "discord.com@elsewhere.test/channels/1", "discord.com.evil.example/channels/1",
            "canary.discord.com/channels/%31", "discord.com:8080/channels/123",
        ] {
            let route = plan(link, settings)
            #expect(route.desktop == nil, "\(link)")
            #expect(route.resolution.action == browser, "\(link)")
        }
    }

    @Test func rulesForcedPickerAndBothDiscordSendersTakePrecedence() {
        var config = settings
        let address = "discord.com/channels/12/34"
        for sender in ["COM.HNC.DISCORD", "com.hnc.discordcanary"] {
            let route = plan(address, config, source: sender)
            #expect(route.desktop == nil)
            #expect(route.resolution.action == browser)
        }
        var session = RoutingSession()
        session.askForNextLink = true
        let url = URL(string: "https://" + address)!
        for modifier in [false, true] {
            let route = session.plan(for: url, sourceApp: nil, modifierHeld: modifier, config: config)
            #expect(route.desktop == nil)
            #expect(route.resolution.action == .prompt)
        }
        let rule = Rule(patterns: [URLPattern(kind: .domain, value: "discord.com")], action: .fallback)
        config.rules = [rule]
        let route = plan(address, config)
        #expect(route.desktop == nil)
        #expect(route.resolution == Resolution(action: browser, rule: rule))
        #expect(plan("canary." + address, config).desktop == nil)
    }

    @Test func bothSwitchesAreRequiredAndOtherAppsAreUnaffected() {
        var config = settings
        config.discordServers = ["12": .canary]
        config.askForDiscordApp = false
        let legacy = plan("discord.com/channels/12", config)
        #expect(legacy.handoff?.bundleIDs == ["com.hnc.Discord", "com.hnc.DiscordCanary"])
        #expect(legacy.resolution.action == browser)
        config.askForDiscordApp = true
        config.setHandoff(.discord, enabled: false)
        #expect(plan("discord.com/channels/12", config).desktop == nil)
        config.setHandoff(.spotify, enabled: true)
        let music = plan("open.spotify.com/track/abc", config)
        #expect(music.handoff?.app == .spotify)
        #expect(music.resolution.action == browser)
    }

    @Test func queuedPromptsRespectSettingsChangesAndBrowserRetries() throws {
        var config = settings
        let route = plan("discord.com/channels/12/34", config)
        var queue = PendingLinks()
        queue.add(route.url, discordPrompt: route.discordPrompt)
        queue.add(route.url, discordPrompt: route.discordPrompt)
        let first = try #require(queue.next()?.discordPrompt)
        first.remember(.canary, in: &config)
        let second = try #require(queue.next()?.discordPrompt)
        #expect(!second.canRemember(in: config))
        second.remember(.discord, in: &config)
        #expect(config.discordServers["12"] == .canary)
        config.discordServers.removeAll()
        config.askForDiscordApp = false
        second.remember(.discord, in: &config)
        #expect(config.discordServers.isEmpty)
        queue.offerAgain(route.url)
        #expect(queue.next() == PendingLink(url: route.url))
    }
}
