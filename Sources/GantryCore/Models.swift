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

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        defaultAction = try c.decodeIfPresent(Action.self, forKey: .defaultAction) ?? .prompt
        promptModifier = try c.decodeIfPresent(ModifierKey.self, forKey: .promptModifier) ?? .function
        stripTracking = try c.decodeIfPresent(Bool.self, forKey: .stripTracking) ?? true
        rules = try c.decodeIfPresent([Rule].self, forKey: .rules) ?? []
        pickerOverrides = try c.decodeIfPresent([String: Bool].self, forKey: .pickerOverrides) ?? [:]
        pickerOrder = try c.decodeIfPresent([String].self, forKey: .pickerOrder) ?? []
        handoffs = try c.decodeIfPresent([String: Bool].self, forKey: .handoffs) ?? [:]
    }
}
