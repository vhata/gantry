import Foundation

/// The order in which browsers and profiles are listed: in the picker (and so which entry each
/// number key picks), the menu-bar menu and Settings. Entries are identified by `Target.key`.
public enum PickerOrder {
    /// The order to show `available` in, given the order the user saved.
    ///
    /// - Saved keys come first, in their saved order. Saved keys that are not available (an
    ///   uninstalled browser, a deleted profile) are skipped.
    /// - Available keys that were never saved (a newly installed browser, a new profile) follow,
    ///   in the order `available` lists them. They go last so that the entries the user has
    ///   already arranged keep their positions and number keys.
    /// - With nothing saved the result is `available` unchanged.
    ///
    /// A key listed twice is shown once, at its first position.
    public static func arrange(available: [String], saved: [String]) -> [String] {
        let known = Set(available)
        return unique(saved.filter(known.contains) + available)
    }

    /// The order to save after the user arranged the entries on screen as `shown`.
    ///
    /// Keys in `previous` that are not in `shown` belong to entries that are missing right now.
    /// Each stays directly after the key it followed before, so an entry that comes back (a
    /// browser reinstalled, a profile list that could not be read for a moment) returns to its
    /// old neighbourhood instead of the end of the list.
    public static func saving(shown: [String], previous: [String]) -> [String] {
        var result = unique(shown)
        let visible = Set(result)
        let old = unique(previous)
        for (index, key) in old.enumerated() where !visible.contains(key) {
            // The key before this one is already in `result`: it is either on screen or was
            // put back by an earlier pass of this loop.
            let position = index == 0 ? 0 : (result.firstIndex(of: old[index - 1]).map { $0 + 1 } ?? result.count)
            result.insert(key, at: position)
        }
        return result
    }

    private static func unique(_ keys: [String]) -> [String] {
        var seen = Set<String>()
        return keys.filter { seen.insert($0).inserted }
    }
}
