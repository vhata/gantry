import Foundation

/// An app (and optionally a browser profile inside it) that a link can be sent to.
public struct Target: Codable, Hashable, Sendable {
    public var bundleID: String
    /// Chromium profile directory name (e.g. "Profile 1"). nil = whatever the browser picks.
    public var profile: String?

    public init(bundleID: String, profile: String? = nil) {
        self.bundleID = bundleID
        self.profile = profile
    }

    public var key: String { profile.map { "\(bundleID)#\($0)" } ?? bundleID }

    /// The bundle ID part of a `key`, or nil when there is none (`""`, `"#"`, `"#Profile 1"`).
    /// Keys come from config.json, so they can be anything.
    public static func bundleID(ofKey key: String) -> String? {
        let id = key.prefix { $0 != "#" }
        return id.isEmpty ? nil : String(id)
    }
}

/// What to do with a link.
public enum Action: Hashable, Sendable {
    case prompt
    case open(Target)
    /// For rules: do whatever `Config.defaultAction` says, so the rule follows that setting.
    case fallback
}

extension Action: Codable {
    private enum CodingKeys: String, CodingKey { case type, bundleID, profile }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        switch try c.decode(String.self, forKey: .type) {
        case "open":
            self = .open(
                Target(
                    bundleID: try c.decode(String.self, forKey: .bundleID),
                    profile: try c.decodeIfPresent(String.self, forKey: .profile)))
        case "default":
            self = .fallback
        default:
            self = .prompt
        }
    }

    /// Whether `json` is an action this build reads in full: a `type` it knows, the fields that
    /// type needs and no key it does not know. Anything else is carried through a save as an
    /// `ActionAsRead`.
    static func understands(_ json: JSONValue) -> Bool {
        guard case .object(let fields) = json, case .string(let type)? = fields["type"],
            fields.keys.allSatisfy({ CodingKeys(stringValue: $0) != nil })
        else { return false }
        switch type {
        case "prompt", "default": return true
        case "open":
            // What `init(from:)` insists on: without these it throws.
            guard case .string? = fields["bundleID"] else { return false }
            switch fields["profile"] {
            case nil, .null?, .string?: return true
            default: return false
            }
        default: return false
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .prompt:
            try c.encode("prompt", forKey: .type)
        case .fallback:
            try c.encode("default", forKey: .type)
        case .open(let target):
            try c.encode("open", forKey: .type)
            try c.encode(target.bundleID, forKey: .bundleID)
            try c.encodeIfPresent(target.profile, forKey: .profile)
        }
    }
}

public enum MatchKind: String, Codable, CaseIterable, Sendable {
    case domain, contains, prefix, wildcard, regex

    public var title: String {
        switch self {
        case .domain: return "Domain"
        case .contains: return "URL contains"
        case .prefix: return "URL starts with"
        case .wildcard: return "Wildcard"
        case .regex: return "Regex"
        }
    }

    public var placeholder: String {
        switch self {
        case .domain: return "github.com (includes subdomains)"
        case .contains: return "/pull/"
        case .prefix: return "https://example.com/docs"
        case .wildcard: return "*.example.com/admin/*"
        case .regex: return #"^https://([\w-]+\.)*example\.com(:\d+)?([/?#]|$)"#
        }
    }
}

public struct URLPattern: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var kind: MatchKind
    public var value: String

    enum CodingKeys: String, CodingKey, CaseIterable { case id, kind, value }

    public init(id: UUID = UUID(), kind: MatchKind = .domain, value: String = "") {
        self.id = id
        self.kind = kind
        self.value = value
    }

    /// Absent fields take the defaults above, except `id`: see `derivedID(for:)`. A `kind` this
    /// build does not know throws, which costs the whole rule: see `Rule.init(from:)`.
    ///
    /// Keys this build does not know are kept by the rule, in `RuleExtras.patternKeys`.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? derivedID(for: decoder)
        kind = try c.decodeIfPresent(MatchKind.self, forKey: .kind) ?? .domain
        value = try c.decodeIfPresent(String.self, forKey: .value) ?? ""
    }
}

/// A rule matches when (any URL pattern matches, or there are none) AND
/// (the link came from one of the source apps, or there are none).
/// A rule with neither patterns nor source apps never matches.
public struct Rule: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var enabled: Bool
    public var patterns: [URLPattern]
    /// Bundle IDs of apps the link was clicked in.
    public var sourceApps: [String]
    public var action: Action
    /// What the file held for this rule that this build does not understand.
    public var extras = RuleExtras()

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case id, name, enabled, patterns, sourceApps, action
    }

    public init(
        id: UUID = UUID(), name: String = "", enabled: Bool = true,
        patterns: [URLPattern] = [], sourceApps: [String] = [], action: Action = .prompt
    ) {
        self.id = id
        self.name = name
        self.enabled = enabled
        self.patterns = patterns
        self.sourceApps = sourceApps
        self.action = action
    }

    /// Absent fields take the defaults above, so a hand-written rule needs no `id`: it gets the
    /// one `derivedID(for:)` works out.
    ///
    /// A field that is present but cannot be read throws, and `Config` then leaves the rule out.
    /// That includes a single unreadable pattern: dropping just the pattern would leave a rule
    /// that matches more links than the one that was written.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? derivedID(for: decoder)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        patterns = try c.decodeIfPresent([URLPattern].self, forKey: .patterns) ?? []
        sourceApps = try c.decodeIfPresent([String].self, forKey: .sourceApps) ?? []
        action = try c.decodeIfPresent(Action.self, forKey: .action) ?? .prompt

        extras.keys = readUnknownKeys(in: decoder, besides: CodingKeys.self)
        extras.action = ActionAsRead(action, from: try? c.decodeIfPresent(JSONValue.self, forKey: .action))
        let patternKeys = Set(URLPattern.CodingKeys.allCases.map(\.stringValue))
        let rawPatterns = (try? c.decodeIfPresent([JSONValue].self, forKey: .patterns)) ?? []
        for (pattern, raw) in zip(patterns, rawPatterns) {
            guard case .object(let fields) = raw else { continue }
            let unknown = fields.filter { !patternKeys.contains($0.key) }
            if !unknown.isEmpty { extras.patternKeys[pattern.id] = unknown }
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(enabled, forKey: .enabled)
        try c.encode(
            patterns.map { PatternOnDisk(pattern: $0, unknownKeys: extras.patternKeys[$0.id] ?? [:]) },
            forKey: .patterns)
        try c.encode(sourceApps, forKey: .sourceApps)
        try c.encode(ActionOnDisk(action: action, asRead: extras.action), forKey: .action)
        try writeUnknownKeys(extras.keys, besides: CodingKeys.self, to: encoder)
    }
}

/// Parts of a rule in the file that this build does not understand, kept so that saving writes
/// them back. They count when rules are compared, so that an outside edit to one of them is
/// taken up rather than overwritten by the next save.
public struct RuleExtras: Hashable, Sendable {
    /// Keys of the rule itself that this build does not know.
    public var keys: [String: JSONValue] = [:]
    /// Unknown keys of the rule's patterns, by pattern id. They are held here and not in
    /// `URLPattern` so that they outlast a pattern being rebuilt from its id, kind and value,
    /// which the rule editor does. An entry whose pattern is gone is not written.
    public var patternKeys: [UUID: [String: JSONValue]] = [:]
    /// The rule's action as the file had it, when this build did not understand all of it.
    public var action: ActionAsRead?

    public init() {}
}

/// An action as the file had it, kept when this build did not understand all of it: a `type` it
/// does not know, which loads as `.prompt`, a key it does not know, or, for `defaultAction`, a
/// value it could not read at all, which also loads as `.prompt`. Saving writes `json` back for
/// as long as the action is still `action`, the value it was read as. Once the user picks a
/// different action, that one is written instead and `json` is left out.
public struct ActionAsRead: Hashable, Sendable {
    public var action: Action
    public var json: JSONValue

    /// nil when there is nothing to carry: no action in the file, or one read in full.
    init?(_ action: Action, from json: JSONValue?) {
        guard let json, json != .null, !Action.understands(json) else { return nil }
        self.action = action
        self.json = json
    }
}

/// A setting as the file had it, kept when this build could not read it. The setting loads as
/// `value`, its default, and saving writes `json` back for as long as it still has that value.
/// Once it is changed in Gantry, the new value is written instead and `json` is left out.
public struct AsRead<Value: Hashable & Sendable>: Hashable, Sendable {
    public var value: Value
    public var json: JSONValue
}

/// The top-level settings in the file that this build could not read, kept so that saving
/// writes them back. `defaultAction` is not here: it has `Config.defaultActionAsRead`.
public struct UnreadSettings: Hashable, Sendable {
    public var promptModifier: AsRead<ModifierKey>?
    public var stripTracking: AsRead<Bool>?
    /// `rules` that is not a list. One entry that cannot be read goes to `Config.unreadRules`.
    public var rules: AsRead<[Rule]>?
    public var pickerOrder: AsRead<[String]>?
    /// `pickerOverrides` that is not an object.
    public var pickerOverrides: AsRead<[String: Bool]>?
    /// Entries of `pickerOverrides` that are not true or false, by key. Each is written back
    /// until `pickerOverrides` has an entry for the same target (`TargetKey.same`).
    public var pickerOverrideEntries: [String: JSONValue] = [:]
    /// `handoffs` that is not an object.
    public var handoffs: AsRead<[String: Bool]>?
    /// Entries of `handoffs` that are not true or false, by key. Each is written back until
    /// `handoffs` has an entry with that key.
    public var handoffEntries: [String: JSONValue] = [:]
    public var askForDiscordApp: AsRead<Bool>?
    /// The whole setting when it was not an object, or individual entries we could not use.
    public var discordServers: AsRead<[String: JSONValue]>?
    public var discordServerEntries: [String: JSONValue] = [:]

    public init() {}
}

/// An entry of `rules` that could not be read, kept so that saving writes it back.
public struct UnreadRule: Hashable, Sendable {
    /// The entry as the file had it.
    public var json: JSONValue
    /// The ids of the rules that were read from above it in the file, top first. See
    /// `Config.rulesForSaving` for how they decide where it is written.
    public var after: [UUID]
}

private struct PatternOnDisk: Encodable {
    let pattern: URLPattern
    let unknownKeys: [String: JSONValue]

    func encode(to encoder: Encoder) throws {
        try pattern.encode(to: encoder)
        try writeUnknownKeys(unknownKeys, besides: URLPattern.CodingKeys.self, to: encoder)
    }
}

private struct ActionOnDisk: Encodable {
    let action: Action
    let asRead: ActionAsRead?

    func encode(to encoder: Encoder) throws {
        if let asRead, asRead.action == action {
            try asRead.json.encode(to: encoder)
        } else {
            try action.encode(to: encoder)
        }
    }
}

/// A setting as a save writes it: what the file had, while the setting is still the value that
/// was read as, and otherwise the setting.
private struct SettingOnDisk<Value: Encodable & Hashable & Sendable>: Encodable {
    let value: Value
    let asRead: AsRead<Value>?

    func encode(to encoder: Encoder) throws {
        if let asRead, asRead.value == value {
            try asRead.json.encode(to: encoder)
        } else {
            try value.encode(to: encoder)
        }
    }
}

/// `pickerOverrides` or `handoffs` as a save writes it: the switches, with each entry that was
/// not true or false put back unless the switches now have one for `sameKey` as it.
private struct SwitchesOnDisk: Encodable {
    let switches: [String: Bool]
    let asRead: AsRead<[String: Bool]>?
    let unreadEntries: [String: JSONValue]
    let sameKey: (String, String) -> Bool

    func encode(to encoder: Encoder) throws {
        if let asRead, asRead.value == switches {
            try asRead.json.encode(to: encoder)
            return
        }
        var entries = switches.mapValues(JSONValue.bool)
        for (key, json) in unreadEntries where !switches.keys.contains(where: { sameKey($0, key) }) {
            entries[key] = json
        }
        try entries.encode(to: encoder)
    }
}

public enum DiscordClient: String, Codable, CaseIterable, Sendable {
    case discord, canary

    /// Discord uses decimal identifiers for servers, channels and messages.
    static func isSnowflake(_ id: String) -> Bool {
        !id.isEmpty && id.count <= 20 && id.allSatisfy { $0.isASCII && $0.isNumber }
    }
}

public enum ModifierKey: String, Codable, CaseIterable, Sendable {
    case none, function, shift, option, control, command

    public var title: String {
        switch self {
        case .none: return "Never"
        case .function: return "fn (Globe)"
        case .shift: return "⇧ Shift"
        case .option: return "⌥ Option"
        case .control: return "⌃ Control"
        case .command: return "⌘ Command"
        }
    }
}

public struct Config: Codable, Equatable, Sendable {
    /// Used when no rule matches.
    public var defaultAction: Action = .prompt
    /// Holding this key while a link opens always shows the picker.
    public var promptModifier: ModifierKey = .function
    public var stripTracking: Bool = true
    public var rules: [Rule] = []
    /// Target.key -> shown in picker. Missing = apps shown, profiles hidden.
    public var pickerOverrides: [String: Bool] = [:]
    /// Target.keys in the order the user arranged them. Empty = apps by name, each followed by
    /// its profiles. See `PickerOrder` for how this is combined with what is installed.
    public var pickerOrder: [String] = []
    /// HandoffApp.rawValue -> hand matching links to that desktop app. Missing = off.
    public var handoffs: [String: Bool] = [:]
    /// Ask which Discord app to use for a link that does not specify one.
    public var askForDiscordApp = false
    /// Discord server ID -> the app chosen for that server.
    public var discordServers: [String: DiscordClient] = [:]
    /// Top-level keys in the file that this build does not know, kept so that saving writes them
    /// back. They are most likely settings from a newer build.
    public var unknownKeys: [String: JSONValue] = [:]
    /// Entries of `rules` in the file that could not be read, in file order. They take no part in
    /// routing and are not shown in Settings; saving writes them back (`rulesForSaving`).
    public var unreadRules: [UnreadRule] = []
    /// `defaultAction` as the file had it, when this build did not understand all of it.
    public var defaultActionAsRead: ActionAsRead?
    /// The other settings as the file had them, where this build could not read them.
    public var unreadSettings = UnreadSettings()

    public init() {}

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case defaultAction, promptModifier, stripTracking, rules, pickerOverrides, pickerOrder, handoffs
        case askForDiscordApp, discordServers
    }

    /// Reads as much as it can. Only data that is not a JSON object throws. A value that cannot
    /// be read costs that one setting, which takes its default, or that one rule, which is set
    /// aside in `unreadRules`. Either is noted in the `ConfigProblems` the decoder carries, if
    /// any: use `Config.load(from:)` to see them. What the file had for the setting is kept
    /// (`unreadSettings`, `defaultActionAsRead`) and written back by a save.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let problems = decoder.userInfo[ConfigProblems.userInfoKey] as? ConfigProblems

        /// The setting, and what the file had for it when that could not be read.
        func read<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> (value: T, unread: JSONValue?) {
            do {
                return (try c.decodeIfPresent(T.self, forKey: key) ?? fallback, nil)
            } catch {
                problems?.add(
                    "\"\(key.stringValue)\" could not be read and was left at its default "
                        + "(\(describe(error, outerPath: 1))).")
                return (fallback, try? c.decode(JSONValue.self, forKey: key))
            }
        }
        func asRead<T>(_ setting: (value: T, unread: JSONValue?)) -> AsRead<T>? {
            setting.unread.map { AsRead(value: setting.value, json: $0) }
        }
        /// The entries that are true or false, the ones that are not, and the whole value when
        /// it is not an object.
        func readSwitches(
            _ key: CodingKeys
        ) -> (switches: [String: Bool], unreadEntries: [String: JSONValue], asRead: AsRead<[String: Bool]>?) {
            let all = read(key, [String: JSONValue]())
            var switches: [String: Bool] = [:]
            var unreadEntries: [String: JSONValue] = [:]
            for (name, value) in all.value {
                if case .bool(let on) = value {
                    switches[name] = on
                } else {
                    unreadEntries[name] = value
                    problems?.add(
                        "\"\(key.stringValue)\" entry \"\(name)\" is not true or false. "
                            + "It is not used and stays in the file.")
                }
            }
            return (switches, unreadEntries, all.unread.map { AsRead(value: [:], json: $0) })
        }

        defaultAction = read(.defaultAction, .prompt).value
        defaultActionAsRead = ActionAsRead(
            defaultAction, from: try? c.decodeIfPresent(JSONValue.self, forKey: .defaultAction))
        let modifier = read(.promptModifier, ModifierKey.function)
        promptModifier = modifier.value
        unreadSettings.promptModifier = asRead(modifier)
        let strip = read(.stripTracking, true)
        stripTracking = strip.value
        unreadSettings.stripTracking = asRead(strip)
        let entries = read(.rules, [Lenient<Rule>]())
        unreadSettings.rules = entries.unread.map { AsRead(value: [], json: $0) }
        for (index, entry) in entries.value.enumerated() {
            switch entry.result {
            case .success(let rule): rules.append(rule)
            case .failure(let error):
                unreadRules.append(UnreadRule(json: entry.json, after: rules.map(\.id)))
                problems?.add(
                    "Rule \(index + 1) could not be read (\(describe(error, outerPath: 2))). "
                        + "It is not used and stays in the file.")
            }
        }
        let overrides = readSwitches(.pickerOverrides)
        pickerOverrides = overrides.switches
        unreadSettings.pickerOverrideEntries = overrides.unreadEntries
        unreadSettings.pickerOverrides = overrides.asRead
        let order = read(.pickerOrder, [String]())
        pickerOrder = order.value
        unreadSettings.pickerOrder = asRead(order)
        let handed = readSwitches(.handoffs)
        handoffs = handed.switches
        unreadSettings.handoffEntries = handed.unreadEntries
        unreadSettings.handoffs = handed.asRead
        let ask = read(.askForDiscordApp, false)
        askForDiscordApp = ask.value
        unreadSettings.askForDiscordApp = asRead(ask)
        let servers = read(.discordServers, [String: JSONValue]())
        unreadSettings.discordServers = asRead(servers)
        for (id, value) in servers.value {
            if DiscordClient.isSnowflake(id), case .string(let name) = value, let client = DiscordClient(rawValue: name)
            {
                discordServers[id] = client
            } else {
                unreadSettings.discordServerEntries[id] = value
                problems?.add(
                    "\"discordServers\" entry \"\(id)\" has an invalid server ID or an unknown app. "
                        + "It is not used and stays in the file.")
            }
        }

        unknownKeys = readUnknownKeys(in: decoder, besides: CodingKeys.self)
    }

    /// What a save writes as `rules`: the rules, with each entry of `unreadRules` put back.
    ///
    /// An unread entry is written straight after the nearest rule above it in the file that is
    /// still in `rules`, wherever that rule now is, or first when none of them is left. So it
    /// keeps its place among the rules around it, follows its neighbour when rules are
    /// reordered, and moves up to the next one when that neighbour is deleted.
    var rulesForSaving: [RuleOnDisk] {
        let present = Set(rules.map(\.id))
        var first: [RuleOnDisk] = []
        var following: [UUID: [RuleOnDisk]] = [:]
        for unread in unreadRules {
            if let neighbour = unread.after.last(where: present.contains) {
                following[neighbour, default: []].append(.unread(unread.json))
            } else {
                first.append(.unread(unread.json))
            }
        }
        // Removing as we go means that two rules sharing an id do not write the entry twice.
        return first + rules.flatMap { [.rule($0)] + (following.removeValue(forKey: $0.id) ?? []) }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(ActionOnDisk(action: defaultAction, asRead: defaultActionAsRead), forKey: .defaultAction)
        let unread = unreadSettings
        try c.encode(SettingOnDisk(value: promptModifier, asRead: unread.promptModifier), forKey: .promptModifier)
        try c.encode(SettingOnDisk(value: stripTracking, asRead: unread.stripTracking), forKey: .stripTracking)
        if let asRead = unread.rules, asRead.value == rules, unreadRules.isEmpty {
            try c.encode(asRead.json, forKey: .rules)
        } else {
            try c.encode(rulesForSaving, forKey: .rules)
        }
        try c.encode(
            SwitchesOnDisk(
                switches: pickerOverrides, asRead: unread.pickerOverrides,
                unreadEntries: unread.pickerOverrideEntries, sameKey: TargetKey.same),
            forKey: .pickerOverrides)
        try c.encode(SettingOnDisk(value: pickerOrder, asRead: unread.pickerOrder), forKey: .pickerOrder)
        try c.encode(
            SwitchesOnDisk(
                switches: handoffs, asRead: unread.handoffs, unreadEntries: unread.handoffEntries, sameKey: ==),
            forKey: .handoffs)
        // Omit the defaults so a file that predates Discord choices saves byte for byte as before.
        if askForDiscordApp || unread.askForDiscordApp != nil {
            try c.encode(
                SettingOnDisk(value: askForDiscordApp, asRead: unread.askForDiscordApp), forKey: .askForDiscordApp)
        }
        var servers = unread.discordServerEntries
        for (id, client) in discordServers { servers[id] = .string(client.rawValue) }
        if !servers.isEmpty || unread.discordServers != nil {
            try c.encode(SettingOnDisk(value: servers, asRead: unread.discordServers), forKey: .discordServers)
        }
        try writeUnknownKeys(unknownKeys, besides: CodingKeys.self, to: encoder)
    }
}

/// One entry of `rules` as a save writes it.
enum RuleOnDisk: Encodable {
    case rule(Rule)
    case unread(JSONValue)

    func encode(to encoder: Encoder) throws {
        switch self {
        case .rule(let rule): try rule.encode(to: encoder)
        case .unread(let json): try json.encode(to: encoder)
        }
    }
}

/// A `Config` read from a file's bytes, with what had to be left out along the way.
public struct ConfigLoad: Equatable, Sendable {
    public var config: Config
    /// One sentence per setting or rule that could not be read. Empty when the file was clean.
    public var problems: [String]
}

extension Config {
    /// Throws only when `data` is not a JSON object. Anything smaller that is wrong is reported
    /// in `problems` and the rest of the file is used.
    public static func load(from data: Data) throws -> ConfigLoad {
        let problems = ConfigProblems()
        let decoder = JSONDecoder()
        decoder.userInfo[ConfigProblems.userInfoKey] = problems
        let config = try decoder.decode(Config.self, from: data)
        return ConfigLoad(config: config, problems: problems.messages)
    }
}

/// Collects what `Config.init(from:)` had to leave out. A class, because a decoder's `userInfo`
/// is the only way to hand something back out of `init(from:)`.
final class ConfigProblems {
    static let userInfoKey = CodingUserInfoKey(rawValue: "net.vhata.gantry.configProblems")!
    private(set) var messages: [String] = []
    func add(_ message: String) { messages.append(message) }
}

/// Any JSON value, for carrying parts of the file this build does not understand.
public enum JSONValue: Codable, Hashable, Sendable {
    case null
    case bool(Bool)
    case integer(Int64)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() {
            self = .null
        } else if let value = try? c.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? c.decode(Int64.self) {
            self = .integer(value)
        } else if let value = try? c.decode(Double.self) {
            self = .number(value)
        } else if let value = try? c.decode(String.self) {
            self = .string(value)
        } else if let value = try? c.decode([JSONValue].self) {
            self = .array(value)
        } else {
            self = .object(try c.decode([String: JSONValue].self))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let value): try c.encode(value)
        case .integer(let value): try c.encode(value)
        case .number(let value): try c.encode(value)
        case .string(let value): try c.encode(value)
        case .array(let value): try c.encode(value)
        case .object(let value): try c.encode(value)
        }
    }
}

/// Decodes to a value or to the error that stopped it, so one bad element of an array does not
/// fail the array. `json` is the element as it was written, whichever way that went.
private struct Lenient<Value: Decodable>: Decodable {
    let result: Result<Value, Error>
    let json: JSONValue

    init(from decoder: Decoder) throws {
        result = Result { try Value(from: decoder) }
        json = try JSONValue(from: decoder)
    }
}

private struct AnyKey: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }
    init(_ string: String) { stringValue = string }
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
}

/// The keys of the object being decoded that are not among `Known`, with their values.
private func readUnknownKeys<Known: CodingKey & CaseIterable>(
    in decoder: Decoder, besides _: Known.Type
) -> [String: JSONValue] {
    guard let all = try? decoder.container(keyedBy: AnyKey.self) else { return [:] }
    let known = Set(Known.allCases.map(\.stringValue))
    var unknown: [String: JSONValue] = [:]
    for key in all.allKeys where !known.contains(key.stringValue) {
        unknown[key.stringValue] = try? all.decode(JSONValue.self, forKey: key)
    }
    return unknown
}

/// Adds `unknownKeys` to the object being encoded, leaving alone any key that is among `Known`.
private func writeUnknownKeys<Known: CodingKey & CaseIterable>(
    _ unknownKeys: [String: JSONValue], besides _: Known.Type, to encoder: Encoder
) throws {
    guard !unknownKeys.isEmpty else { return }
    let known = Set(Known.allCases.map(\.stringValue))
    var all = encoder.container(keyedBy: AnyKey.self)
    for (name, value) in unknownKeys where !known.contains(name) {
        try all.encode(value, forKey: AnyKey(name))
    }
}

/// An id for a rule or pattern that the file gives none, worked out from where it is in the file
/// and what it holds, so that every load of the same file gives the same id.
///
/// A random id would make each load differ from the one before, and so from what is in memory.
/// The position is part of it because two entries written alike still need different ids. The id
/// reaches the file with the next save, like any other; loading alone does not write it.
private func derivedID(for decoder: Decoder) -> UUID {
    var hash = StableHash()
    for key in decoder.codingPath {
        hash.add(key.intValue.map { "#\($0)" } ?? key.stringValue)
    }
    if let json = try? JSONValue(from: decoder) { json.add(to: &hash) }
    return hash.uuid
}

/// FNV-1a, twice over with different starting values, for 128 bits that are the same on every
/// run. `Hasher` is seeded per process, so it cannot be used for this.
struct StableHash {
    private var low: UInt64 = 0xcbf2_9ce4_8422_2325
    private var high: UInt64 = 0x6c62_272e_07bb_0142

    mutating func add(_ byte: UInt8) {
        low = (low ^ UInt64(byte)) &* 0x0000_0100_0000_01b3
        high = (high ^ UInt64(byte ^ 0x5c)) &* 0x0000_0100_0000_01b3
    }

    mutating func add(_ number: UInt64) {
        for shift in stride(from: 0, to: 64, by: 8) { add(UInt8(truncatingIfNeeded: number >> shift)) }
    }

    /// The length goes in first so that "ab", "c" and "a", "bc" differ.
    mutating func add(_ string: String) {
        add(UInt64(string.utf8.count))
        for byte in string.utf8 { add(byte) }
    }

    /// The two halves as a UUID, marked as version 8 (made up by the application), variant 1.
    var uuid: UUID {
        var bytes = (0..<8).map { UInt8(truncatingIfNeeded: high >> (56 - 8 * $0)) }
        bytes += (0..<8).map { UInt8(truncatingIfNeeded: low >> (56 - 8 * $0)) }
        bytes[6] = (bytes[6] & 0x0f) | 0x80
        bytes[8] = (bytes[8] & 0x3f) | 0x80
        return UUID(
            uuid: (
                bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]
            ))
    }
}

extension JSONValue {
    /// Feeds the value to `hash` so that equal values give equal hashes: each kind has its own
    /// tag, and an object's keys go in sorted.
    fileprivate func add(to hash: inout StableHash) {
        switch self {
        case .null: hash.add(UInt8(0))
        case .bool(let value): hash.add(UInt8(value ? 2 : 1))
        case .integer(let value):
            hash.add(UInt8(3))
            hash.add(UInt64(bitPattern: value))
        case .number(let value):
            hash.add(UInt8(4))
            hash.add(value.bitPattern)
        case .string(let value):
            hash.add(UInt8(5))
            hash.add(value)
        case .array(let values):
            hash.add(UInt8(6))
            hash.add(UInt64(values.count))
            for value in values { value.add(to: &hash) }
        case .object(let fields):
            hash.add(UInt8(7))
            hash.add(UInt64(fields.count))
            for (key, value) in fields.sorted(by: { $0.key < $1.key }) {
                hash.add(key)
                value.add(to: &hash)
            }
        }
    }
}

/// A decoding error as a short phrase for the user: what is wrong and where. `outerPath` is
/// how many leading path components the caller's own sentence already names.
private func describe(_ error: Error, outerPath: Int) -> String {
    func place(_ path: [CodingKey]) -> String {
        let parts = path.dropFirst(outerPath).map { $0.intValue.map { "item \($0 + 1)" } ?? $0.stringValue }
        return parts.isEmpty ? "" : " in " + parts.joined(separator: ", ")
    }
    guard let error = error as? DecodingError else { return error.localizedDescription }
    switch error {
    case .keyNotFound(let key, let context):
        return "\"\(key.stringValue)\" is missing" + place(context.codingPath)
    case .typeMismatch(_, let context), .valueNotFound(_, let context):
        return "wrong kind of value" + place(context.codingPath)
    case .dataCorrupted(let context):
        return "unrecognised value" + place(context.codingPath)
    @unknown default:
        return "unreadable value"
    }
}
