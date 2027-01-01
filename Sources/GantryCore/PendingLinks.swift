import Foundation

/// A link waiting for the picker, with an optional line telling the user why it is being asked
/// about (for example, the browser it was sent to could not open it).
public struct PendingLink: Equatable, Sendable {
    public var url: URL
    public var note: String?
    public var discordPrompt: DiscordPrompt?

    public init(url: URL, note: String? = nil, discordPrompt: DiscordPrompt? = nil) {
        self.url = url
        self.note = note
        self.discordPrompt = discordPrompt
    }
}

/// The links waiting for the picker, oldest first. A link leaves only through `next()` or
/// `removeAll()`, and both hand it to the caller, so nothing is discarded here.
public struct PendingLinks: Equatable, Sendable {
    public private(set) var links: [PendingLink] = []

    public init() {}

    public var isEmpty: Bool { links.isEmpty }

    /// Queues a newly arrived link behind the ones already waiting.
    public mutating func add(_ url: URL, note: String? = nil, discordPrompt: DiscordPrompt? = nil) {
        links.append(PendingLink(url: url, note: note, discordPrompt: discordPrompt))
    }

    /// Puts back a link the user already answered but that did not open. It goes to the front,
    /// so it is asked about again before any link that arrived after it.
    public mutating func offerAgain(_ url: URL, note: String? = nil) {
        links.insert(PendingLink(url: url, note: note), at: 0)
    }

    /// Takes the link to ask about next, or nil when none is waiting.
    public mutating func next() -> PendingLink? {
        links.isEmpty ? nil : links.removeFirst()
    }

    /// Empties the queue and returns what was in it, oldest first.
    public mutating func removeAll() -> [PendingLink] {
        defer { links = [] }
        return links
    }
}
