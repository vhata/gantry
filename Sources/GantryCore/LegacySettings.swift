import Foundation

/// Carrying settings over from the app's old name.
public enum LegacySettings {
    /// Copies the settings file at `legacy` to `current` when there is one to copy and nothing
    /// at `current` yet. Returns whether it copied. The old file is left where it was.
    ///
    /// A launch on which this returns true is the first under the new name: macOS sees a new
    /// app, so the user has to make it the default browser again.
    public static func copy(from legacy: URL, to current: URL) throws -> Bool {
        let fm = FileManager.default
        guard !fm.fileExists(atPath: current.path), fm.fileExists(atPath: legacy.path) else { return false }
        try fm.createDirectory(at: current.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.copyItem(at: legacy, to: current)
        return true
    }
}
