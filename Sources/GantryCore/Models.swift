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
        case .regex: return "^https://[^/]+\\.corp\\.example\\.com/"
        }
    }
}

public struct URLPattern: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var kind: MatchKind
    public var value: String

    public init(id: UUID = UUID(), kind: MatchKind = .domain, value: String = "") {
        self.id = id
        self.kind = kind
        self.value = value
    }

    /// Absent fields take the defaults above. A `kind` this build does not know throws, which
    /// costs the whole rule: see `Rule.init(from:)`.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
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

    /// Absent fields take the defaults above, so a hand-written rule needs no `id`.
    ///
    /// A field that is present but cannot be read throws, and `Config` then leaves the rule out.
    /// That includes a single unreadable pattern: dropping just the pattern would leave a rule
    /// that matches more links than the one that was written.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        patterns = try c.decodeIfPresent([URLPattern].self, forKey: .patterns) ?? []
        sourceApps = try c.decodeIfPresent([String].self, forKey: .sourceApps) ?? []
        action = try c.decodeIfPresent(Action.self, forKey: .action) ?? .prompt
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
    /// Top-level keys in the file that this build does not know, kept so that saving writes them
    /// back. They are most likely settings from a newer build.
    public var unknownKeys: [String: JSONValue] = [:]

    public init() {}

    /// Bundle IDs of apps switched on in `pickerOverrides`, which are listed even if they do not
    /// look like browsers. Keys with no bundle ID in them are ignored.
    public var handAddedBundleIDs: Set<String> {
        Set(pickerOverrides.filter(\.value).keys.compactMap(Target.bundleID(ofKey:)))
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case defaultAction, promptModifier, stripTracking, rules, pickerOverrides, pickerOrder, handoffs
    }

    /// Reads as much as it can. Only data that is not a JSON object throws. A value that cannot
    /// be read costs that one setting (or that one rule), which takes its default, and is noted
    /// in the `ConfigProblems` the decoder carries, if any: use `Config.load(from:)` to see them.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let problems = decoder.userInfo[ConfigProblems.userInfoKey] as? ConfigProblems

        func read<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            do {
                return try c.decodeIfPresent(T.self, forKey: key) ?? fallback
            } catch {
                problems?.add(
                    "\"\(key.stringValue)\" could not be read and was left at its default "
                        + "(\(describe(error, outerPath: 1))).")
                return fallback
            }
        }
        func readSwitches(_ key: CodingKeys) -> [String: Bool] {
            var switches: [String: Bool] = [:]
            for (name, value) in read(key, [String: JSONValue]()) {
                if case .bool(let on) = value {
                    switches[name] = on
                } else {
                    problems?.add("\"\(key.stringValue)\" entry \"\(name)\" is not true or false and was ignored.")
                }
            }
            return switches
        }

        defaultAction = read(.defaultAction, .prompt)
        promptModifier = read(.promptModifier, .function)
        stripTracking = read(.stripTracking, true)
        for (index, entry) in read(.rules, [Lenient<Rule>]()).enumerated() {
            switch entry.result {
            case .success(let rule): rules.append(rule)
            case .failure(let error):
                problems?.add(
                    "Rule \(index + 1) could not be read and was skipped (\(describe(error, outerPath: 2))).")
            }
        }
        pickerOverrides = readSwitches(.pickerOverrides)
        pickerOrder = read(.pickerOrder, [])
        handoffs = readSwitches(.handoffs)

        let known = Set(CodingKeys.allCases.map(\.stringValue))
        let all = try decoder.container(keyedBy: AnyKey.self)
        for key in all.allKeys where !known.contains(key.stringValue) {
            unknownKeys[key.stringValue] = try? all.decode(JSONValue.self, forKey: key)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(defaultAction, forKey: .defaultAction)
        try c.encode(promptModifier, forKey: .promptModifier)
        try c.encode(stripTracking, forKey: .stripTracking)
        try c.encode(rules, forKey: .rules)
        try c.encode(pickerOverrides, forKey: .pickerOverrides)
        try c.encode(pickerOrder, forKey: .pickerOrder)
        try c.encode(handoffs, forKey: .handoffs)

        let known = Set(CodingKeys.allCases.map(\.stringValue))
        var all = encoder.container(keyedBy: AnyKey.self)
        for (name, value) in unknownKeys where !known.contains(name) {
            try all.encode(value, forKey: AnyKey(name))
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
/// fail the array.
private struct Lenient<Value: Decodable>: Decodable {
    let result: Result<Value, Error>

    init(from decoder: Decoder) throws {
        result = Result { try Value(from: decoder) }
    }
}

private struct AnyKey: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }
    init(_ string: String) { stringValue = string }
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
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
