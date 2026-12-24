import Foundation

/// How bundle identifiers are compared. LaunchServices finds an app whatever the case of the
/// identifier it is asked for, so `com.google.chrome` in a hand-edited config.json launches
/// Chrome. Everything that compares identifiers has to agree with that, or the same app is
/// treated as two.
///
/// Identifiers are never rewritten: the spelling in the file, or the one the app declares, is
/// kept and only the comparison ignores case.
public enum BundleID {
    /// The form identifiers are compared in. Not for display or for saving.
    public static func folded(_ id: String) -> String {
        // `lowercased()` uses no locale, so "I" never becomes a dotless i.
        id.lowercased()
    }

    public static func same(_ a: String, _ b: String) -> Bool { folded(a) == folded(b) }

    public static func contains<S: Sequence>(_ id: String, in ids: S) -> Bool where S.Element == String {
        let wanted = folded(id)
        return ids.contains { folded($0) == wanted }
    }

    /// The value stored for `id` in a table keyed by bundle identifier, whatever the case of
    /// either. The exact spelling wins if the table has several.
    public static func value<Value>(for id: String, in table: [String: Value]) -> Value? {
        TargetKey.value(for: id, in: table)
    }
}

extension Target {
    /// Whether both name the same app and profile. Profile names are directory names passed to
    /// the browser as they are, so they are compared exactly.
    public func isSame(as other: Target) -> Bool {
        BundleID.same(bundleID, other.bundleID) && profile == other.profile
    }

    /// Whether this target is the app with that bundle identifier, with or without a profile.
    public func isApp(_ bundleID: String) -> Bool { BundleID.same(self.bundleID, bundleID) }
}

/// Comparing and looking up `Target.key`s (`bundleID` or `bundleID#profile`), which key
/// `Config.pickerOverrides` and fill `Config.pickerOrder`. The bundle identifier part ignores
/// case; the profile part does not.
public enum TargetKey {
    /// The form keys are compared in. Not for display or for saving.
    public static func folded(_ key: String) -> String {
        guard let hash = key.firstIndex(of: "#") else { return BundleID.folded(key) }
        return BundleID.folded(String(key[..<hash])) + key[hash...]
    }

    public static func same(_ a: String, _ b: String) -> Bool { folded(a) == folded(b) }

    /// The key in `table` that stands for `key`: the exact spelling if it is there, otherwise
    /// one that differs only in the case of its bundle identifier. If several do, the one that
    /// sorts first, so the answer does not change from run to run.
    public static func stored<Value>(_ key: String, in table: [String: Value]) -> String? {
        if table[key] != nil { return key }
        let wanted = folded(key)
        return table.keys.filter { folded($0) == wanted }.min()
    }

    public static func value<Value>(for key: String, in table: [String: Value]) -> Value? {
        stored(key, in: table).flatMap { table[$0] }
    }

    /// Stores `value` under the spelling already in `table`, if there is one, so that a file
    /// written with `com.google.chrome` does not grow a second `com.google.Chrome` entry.
    public static func set<Value>(_ value: Value, for key: String, in table: inout [String: Value]) {
        table[stored(key, in: table) ?? key] = value
    }

    /// `keys` with each one that stands for an entry of `available` spelled the way `available`
    /// spells it. Keys for nothing in `available` are left alone. Use it on a saved order before
    /// handing it to `PickerOrder`, which compares keys exactly.
    public static func respelled(_ keys: [String], toMatch available: [String]) -> [String] {
        var spelling: [String: String] = [:]
        for key in available { spelling[folded(key)] = spelling[folded(key)] ?? key }
        return keys.map { spelling[folded($0)] ?? $0 }
    }
}
