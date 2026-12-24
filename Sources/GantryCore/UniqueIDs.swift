import Foundation

/// Settings and the rule editor find rules and patterns by `id`, so two with the same id (a rule
/// copied and pasted in config.json) would make an edit to the second land on the first.
public enum UniqueIDs {
    /// `rules` with every id different. The first rule to use an id keeps it and each later one
    /// gets a replacement; the same goes for the patterns inside each rule. Order and everything
    /// else are unchanged, and rules that were already distinct come back equal to what went in.
    ///
    /// The same rules always come back with the same ids, so reading a file twice gives the same
    /// settings both times. A replacement is never an id that another rule in `rules` came in
    /// with, wherever that rule is: a replacement that has been saved stays with the rule it was
    /// saved on when the rule it was copied from is pasted in again.
    ///
    /// `replacement` gives the id to use in place of a repeated one. It is asked again with the
    /// next `attempt`, counting from 1, for as long as what it gives is taken.
    public static func rules(
        _ rules: [Rule], replacement: (_ repeated: UUID, _ attempt: Int) -> UUID = UniqueIDs.replacement
    ) -> [Rule] {
        let ruleIDs = distinct(rules.map(\.id), replacement: replacement)
        return zip(rules, ruleIDs).map { rule, id in
            var rule = rule
            rule.id = id
            let patternIDs = distinct(rule.patterns.map(\.id), replacement: replacement)
            for index in rule.patterns.indices { rule.patterns[index].id = patternIDs[index] }
            return rule
        }
    }

    /// The id that stands in for `repeated`, the same on every run. It depends only on the id
    /// and how many replacements for it were already taken, not on where the rule is in the
    /// file, so adding or moving other rules does not change it.
    public static func replacement(for repeated: UUID, attempt: Int) -> UUID {
        var hash = StableHash()
        hash.add("replacement for a repeated id")
        hash.add(repeated.uuidString)
        hash.add(UInt64(attempt))
        return hash.uuid
    }

    /// `ids` with each one after the first of its kind replaced, in the same order.
    private static func distinct(_ ids: [UUID], replacement: (UUID, Int) -> UUID) -> [UUID] {
        // Every id that came in is off limits as a replacement, including ones further down.
        var taken = Set(ids)
        var kept = Set<UUID>()
        return ids.map { id in
            if kept.insert(id).inserted { return id }
            var attempt = 1
            var new = replacement(id, attempt)
            while !taken.insert(new).inserted {
                attempt += 1
                new = replacement(id, attempt)
            }
            return new
        }
    }
}
