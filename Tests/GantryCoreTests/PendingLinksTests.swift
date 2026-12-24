import Foundation
import Testing

@testable import GantryCore

private let first = URL(string: "https://example.com/1")!
private let second = URL(string: "https://example.com/2")!
private let third = URL(string: "https://example.com/3")!

@Test func linksComeOutInTheOrderTheyArrived() {
    var queue = PendingLinks()
    queue.add(first)
    queue.add(second)
    #expect(queue.next() == PendingLink(url: first))
    #expect(queue.next() == PendingLink(url: second))
    #expect(queue.next() == nil)
    #expect(queue.isEmpty)
}

@Test func takingOneLinkLeavesTheOthersWaiting() {
    var queue = PendingLinks()
    queue.add(first)
    queue.add(second)
    queue.add(third)
    _ = queue.next()
    #expect(queue.links.map(\.url) == [second, third])
}

@Test func aLinkOfferedAgainIsAskedAboutBeforeLaterArrivals() {
    var queue = PendingLinks()
    queue.add(first)
    queue.add(second)
    let taken = queue.next()!
    queue.add(third)
    queue.offerAgain(taken.url, note: "Safari could not open it.")
    #expect(queue.next() == PendingLink(url: first, note: "Safari could not open it."))
    #expect(queue.links.map(\.url) == [second, third])
}

@Test func theNoteTravelsWithItsLink() {
    var queue = PendingLinks()
    queue.add(first, note: "why")
    queue.add(second)
    #expect(queue.next()?.note == "why")
    #expect(queue.next()?.note == nil)
}

@Test func removeAllReturnsEveryWaitingLinkAndEmptiesTheQueue() {
    var queue = PendingLinks()
    queue.add(first)
    queue.add(second, note: "why")
    #expect(queue.removeAll() == [PendingLink(url: first), PendingLink(url: second, note: "why")])
    #expect(queue.isEmpty)
    #expect(queue.removeAll().isEmpty)
}
