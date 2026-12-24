import Foundation

/// Reading and writing config.json. Kept here rather than in the app so that what counts as a
/// first run, and what happens to a symlinked file, is covered by tests.
public enum ConfigFile {
    public enum ReadResult {
        /// Nothing at that path: a first run.
        case missing
        /// The file was read. `ConfigLoad.problems` lists anything in it that was left out.
        case loaded(ConfigLoad, Data)
        /// Something is there but no settings could be had from it: it could not be opened
        /// (the bytes are nil), or it is not a JSON object. The file must not be overwritten on
        /// the strength of this.
        case unreadable(reason: String, Data?)
    }

    public static func read(at url: URL) -> ReadResult {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            let missing: Set<Int> = [NSFileReadNoSuchFileError, NSFileNoSuchFileError]
            let cocoa = error as NSError
            if cocoa.domain == NSCocoaErrorDomain, missing.contains(cocoa.code) { return .missing }
            return .unreadable(reason: error.localizedDescription, nil)
        }
        do {
            return .loaded(try Config.load(from: data), data)
        } catch {
            return .unreadable(reason: "It is not valid JSON, or not a JSON object.", data)
        }
    }

    /// Writes `config` and returns the bytes written. A symlink at `url` is followed, so the
    /// file it points to is replaced and the link stays.
    @discardableResult
    public static func write(_ config: Config, to url: URL) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(config)
        let destination = followingSymlinks(url)
        try FileManager.default.createDirectory(
            at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: destination, options: .atomic)
        return data
    }

    /// The file `url` leads to. Unlike `resolvingSymlinksInPath`, this also follows a link whose
    /// target does not exist yet.
    private static func followingSymlinks(_ url: URL) -> URL {
        var current = url
        // The limit only stops a loop of links; the write then fails and is reported.
        for _ in 0..<32 {
            guard let target = try? FileManager.default.destinationOfSymbolicLink(atPath: current.path) else {
                break
            }
            current = URL(fileURLWithPath: target, relativeTo: current.deletingLastPathComponent()).standardizedFileURL
        }
        return current
    }
}
