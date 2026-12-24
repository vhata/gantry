import Foundation

/// Settings and the rule editor find rules and patterns by `id`, so two with the same id (a rule
/// copied and pasted in config.json) would make an edit to the second land on the first.
public enum UniqueIDs {
    /// `rules` with every id different. The first rule to use an id keeps it and each later one
    /// gets a new id; the same goes for the patterns inside each rule. Order and everything else
    /// are unchanged, and rules that were already distinct come back equal to what went in.
    public static func rules(_ rules: [Rule], newID: () -> UUID = { UUID() }) -> [Rule] {
        var seen = Set<UUID>()
        func fresh(_ id: UUID) -> UUID {
            var id = id
            while !seen.insert(id).inserted { id = newID() }
            return id
        }
        return rules.map { rule in
            var rule = rule
            rule.id = fresh(rule.id)
            var seenPatterns = Set<UUID>()
            rule.patterns = rule.patterns.map { pattern in
                var pattern = pattern
                while !seenPatterns.insert(pattern.id).inserted { pattern.id = newID() }
                return pattern
            }
            return rule
        }
    }
}
