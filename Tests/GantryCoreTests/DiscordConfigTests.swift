import Foundation
import Testing

@testable import GantryCore

struct DiscordConfigTests {
    private func load(_ json: String) throws -> ConfigLoad {
        try Config.load(from: Data(json.utf8))
    }

    private func saved(_ config: Config) throws -> [String: JSONValue] {
        try JSONDecoder().decode([String: JSONValue].self, from: JSONEncoder().encode(config))
    }

    @Test func defaultsLeaveOlderFilesAlone() throws {
        let loaded = try load(#"{"handoffs":{"discord":true}}"#)
        #expect(loaded.problems.isEmpty)
        #expect(!loaded.config.askForDiscordApp)
        #expect(loaded.config.discordServers.isEmpty)
        let json = try saved(loaded.config)
        #expect(json["askForDiscordApp"] == nil)
        #expect(json["discordServers"] == nil)
        #expect(json["handoffs"] == .object(["discord": .bool(true)]))
    }

    @Test func bothAppsRoundTripAndSwitchingOffKeepsTheChoices() throws {
        var config = Config()
        config.askForDiscordApp = true
        config.discordServers = ["1": .discord, "12345678901234567890": .canary]
        let loaded = try Config.load(from: JSONEncoder().encode(config))
        #expect(loaded.problems.isEmpty)
        #expect(loaded.config == config)
        config.askForDiscordApp = false
        let json = try saved(config)
        #expect(json["askForDiscordApp"] == nil)
        #expect(
            json["discordServers"] == .object(["1": .string("discord"), "12345678901234567890": .string("canary")]))
    }

    @Test func unreadSettingsReturnWhenRestoredToTheirDefaults() throws {
        let loaded = try load(#"{"askForDiscordApp":"sometimes","discordServers":["future"]}"#)
        var config = loaded.config
        #expect(loaded.problems.count == 2)
        #expect(!config.askForDiscordApp)
        #expect(config.discordServers.isEmpty)
        config.askForDiscordApp = true
        config.discordServers["42"] = .canary
        #expect(try saved(config)["askForDiscordApp"] == .bool(true))
        #expect(try saved(config)["discordServers"] == .object(["42": .string("canary")]))
        config.askForDiscordApp = false
        config.discordServers.removeAll()
        config.stripTracking = false
        #expect(try saved(config)["askForDiscordApp"] == .string("sometimes"))
        #expect(try saved(config)["discordServers"] == .array([.string("future")]))
    }

    @Test func validServersSurviveAlongsideUnknownAppsAndInvalidIDs() throws {
        let loaded = try load(
            #"""
            {"discordServers":{"1":"discord","2":"ptb","3":{"app":"future"},"4":null,
                               "@me":"discord","":"canary","１２":"canary","123456789012345678901":"discord"}}
            """#)
        var config = loaded.config
        #expect(loaded.problems.count == 7)
        #expect(config.discordServers == ["1": .discord])
        #expect(try Config.load(from: JSONEncoder().encode(config)).config == config)
        config.discordServers = ["2": .canary]
        #expect(
            try saved(config)["discordServers"]
                == .object([
                    "2": .string("canary"), "3": .object(["app": .string("future")]), "4": .null,
                    "@me": .string("discord"), "": .string("canary"), "１２": .string("canary"),
                    "123456789012345678901": .string("discord"),
                ]))
    }

    @Test func outsideEditsToUnreadChoicesCountForEquality() throws {
        let first = try load(#"{"discordServers":{"42":"ptb"}}"#).config
        let changed = try load(#"{"discordServers":{"42":"other"}}"#).config
        #expect(first != changed)
        #expect(try load(#"{"askForDiscordApp":1}"#).config != Config())
        #expect(try load(#"{"discordServers":false}"#).config != Config())
    }
}
