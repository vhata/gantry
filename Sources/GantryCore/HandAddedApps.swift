import Foundation

/// Apps the user added to the Browsers list because they were not detected as browsers.
///
/// Nothing in config.json marks an app as added by hand. What keeps one listed is its entry in
/// `Config.pickerOverrides`, switched on or off: a detected browser is listed with or without
/// an entry, and any other app only while it has one.
public enum HandAddedApps {
    /// Bundle IDs to list as well as the detected browsers: every app with an entry in
    /// `overrides`, whichever way it is switched. Keys with no bundle ID in them are ignored.
    public static func candidates(in overrides: [String: Bool]) -> Set<String> {
        Set(overrides.keys.compactMap(Target.bundleID(ofKey:)))
    }

    /// The apps that are listed only because of their entry, given the bundle IDs `detected`
    /// as browsers. These are the ones that can be removed from the list.
    public static func listedOnlyByHand(overrides: [String: Bool], detected: Set<String>) -> Set<String> {
        // Without regard to case, like every other bundle identifier comparison (`BundleID`).
        candidates(in: overrides).filter { !BundleID.contains($0, in: detected) }
    }

    /// `overrides` without the entries for `bundleID` and its profiles, which takes a
    /// hand-added app off the list.
    public static func removing(_ bundleID: String, from overrides: [String: Bool]) -> [String: Bool] {
        overrides.filter { key, _ in
            guard let id = Target.bundleID(ofKey: key) else { return true }
            return !BundleID.same(id, bundleID)
        }
    }
}
