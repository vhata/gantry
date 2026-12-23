import Foundation
import Testing

@testable import GantryCore

private let natural = ["chrome", "chrome#Default", "chrome#Profile 1", "safari", "vivaldi", "vivaldi#Default"]

@Test func emptySavedOrderKeepsTheNaturalOrder() {
    #expect(PickerOrder.arrange(available: natural, saved: []) == natural)
}

@Test func savedOrderIsFollowedAndProfilesMoveIndependentlyOfTheirApp() {
    let saved = ["chrome#Profile 1", "vivaldi#Default", "chrome#Default", "safari", "vivaldi", "chrome"]
    #expect(PickerOrder.arrange(available: natural, saved: saved) == saved)
}

@Test func savedKeysThatNoLongerExistAreIgnored() {
    let saved = ["firefox", "safari", "chrome#Gone", "chrome"]
    let available = ["chrome", "safari"]
    #expect(PickerOrder.arrange(available: available, saved: saved) == ["safari", "chrome"])
}

@Test func unsavedEntriesFollowTheSavedOnesInNaturalOrder() {
    let saved = ["vivaldi#Default", "chrome#Profile 1"]
    #expect(
        PickerOrder.arrange(available: natural, saved: saved)
            == ["vivaldi#Default", "chrome#Profile 1", "chrome", "chrome#Default", "safari", "vivaldi"])
}

@Test func aNewEntryDoesNotMoveArrangedOnes() {
    let saved = ["safari", "chrome"]
    let before = PickerOrder.arrange(available: ["chrome", "safari"], saved: saved)
    let after = PickerOrder.arrange(available: ["arc", "chrome", "safari"], saved: saved)
    #expect(before == ["safari", "chrome"])
    #expect(after == ["safari", "chrome", "arc"])
}

@Test func duplicateKeysAreShownOnce() {
    #expect(PickerOrder.arrange(available: ["a", "b", "a"], saved: ["b", "b", "a"]) == ["b", "a"])
}

@Test func savingKeepsWhatIsShownInItsOrder() {
    let shown = ["safari", "chrome#Default", "chrome"]
    let saved = PickerOrder.saving(shown: shown, previous: [])
    #expect(saved == shown)
    #expect(PickerOrder.arrange(available: ["chrome", "chrome#Default", "safari"], saved: saved) == shown)
}

@Test func savingKeepsMissingEntriesNextToTheirOldNeighbours() {
    // Firefox and a Chrome profile are saved but missing right now; the user swaps the rest.
    let previous = ["firefox", "chrome", "chrome#Work", "safari", "vivaldi"]
    let saved = PickerOrder.saving(shown: ["vivaldi", "safari", "chrome"], previous: previous)
    #expect(saved == ["firefox", "vivaldi", "safari", "chrome", "chrome#Work"])
    // What is on screen is unchanged by the missing keys...
    #expect(
        PickerOrder.arrange(available: ["chrome", "safari", "vivaldi"], saved: saved) == [
            "vivaldi", "safari", "chrome",
        ])
    // ...and they return to their places when they come back.
    #expect(
        PickerOrder.arrange(available: ["chrome", "chrome#Work", "firefox", "safari", "vivaldi"], saved: saved)
            == saved)
}

@Test func savingKeepsARunOfMissingEntriesTogether() {
    let saved = PickerOrder.saving(shown: ["b", "a"], previous: ["a", "x", "y", "b"])
    #expect(saved == ["b", "a", "x", "y"])
}

@Test func pickerOrderIsSavedAndDefaultsToEmpty() throws {
    var config = Config()
    config.pickerOrder = ["safari", "chrome#Default"]
    let data = try JSONEncoder().encode(config)
    #expect(try JSONDecoder().decode(Config.self, from: data).pickerOrder == ["safari", "chrome#Default"])
    let old = Data(#"{"pickerOverrides":{"chrome#Default":true},"stripTracking":false}"#.utf8)
    let loaded = try JSONDecoder().decode(Config.self, from: old)
    #expect(loaded.pickerOrder == [])
    #expect(loaded.pickerOverrides == ["chrome#Default": true])
}
