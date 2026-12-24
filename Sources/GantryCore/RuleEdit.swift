import Foundation

/// Saving a rule from the rule editor. The editor works on a copy, and config.json can be
/// reloaded while it is open, so the list it saves into may not be the one it started from.
public enum RuleEdit {
    /// What happened to the rule in the list while the editor had a copy of it open.
    public enum Conflict: Equatable, Sendable {
        /// The rule in the list is no longer the one the editor opened.
        case changed
        /// The rule is no longer in the list.
        case deleted
    }

    /// Whether saving `saving` into `rules` would undo a change made since the editor opened.
    ///
    /// - `opened` is the rule as it was when the editor opened, or nil for a new rule, which
    ///   has nothing to conflict with.
    /// - A rule that only moved in the list has not changed.
    /// - A change that already says what is being saved is not a conflict either.
    public static func conflict(opened: Rule?, saving: Rule, in rules: [Rule]) -> Conflict? {
        guard let opened else { return nil }
        guard let current = rules.first(where: { $0.id == opened.id }) else { return .deleted }
        return current == opened || current == saving ? nil : .changed
    }

    /// `rules` with `rule` saved: in place of the rule with the same id, or at the end.
    public static func saving(_ rule: Rule, into rules: [Rule]) -> [Rule] {
        var result = rules
        if let index = result.firstIndex(where: { $0.id == rule.id }) {
            result[index] = rule
        } else {
            result.append(rule)
        }
        return result
    }
}
