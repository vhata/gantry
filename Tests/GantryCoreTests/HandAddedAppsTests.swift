import Foundation
import Testing

@testable import GantryCore

@Test func anAppSwitchedOffIsStillACandidateForTheList() {
    let overrides = ["com.a": true, "com.b": false, "com.c#Profile 1": false]
    #expect(HandAddedApps.candidates(in: overrides) == ["com.a", "com.b", "com.c"])
}

@Test func keysWithoutABundleIDNameNoCandidate() {
    #expect(HandAddedApps.candidates(in: ["": true, "#": false, "#Profile 1": true]) == [])
    #expect(HandAddedApps.candidates(in: [:]) == [])
}

@Test func onlyAppsNotDetectedAsBrowsersCountAsAddedByHand() {
    let overrides = ["com.browser": false, "com.browser#Work": true, "com.terminal": false, "com.notes": true]
    #expect(
        HandAddedApps.listedOnlyByHand(overrides: overrides, detected: ["com.browser", "com.other"])
            == ["com.terminal", "com.notes"])
}

@Test func removingAnAppDropsItsEntryAndItsProfilesOnly() {
    let overrides = ["com.a": false, "com.a#Work": true, "com.ab": true, "com.b": false]
    let result = HandAddedApps.removing("com.a", from: overrides)
    #expect(result == ["com.ab": true, "com.b": false])
    #expect(!HandAddedApps.candidates(in: result).contains("com.a"))
}

@Test func removingAnAppThatHasNoEntryChangesNothing() {
    let overrides = ["com.a": true]
    #expect(HandAddedApps.removing("com.z", from: overrides) == overrides)
}

@Test func handAddedAppsIgnoreTheCaseOfBundleIdentifiers() {
    let overrides = ["com.apple.textedit": false, "com.google.chrome": false, "com.google.chrome#Default": true]
    // Chrome is a detected browser under the spelling it declares, so only TextEdit is by hand.
    #expect(
        HandAddedApps.listedOnlyByHand(overrides: overrides, detected: ["com.google.Chrome"])
            == ["com.apple.textedit"])
    // Removing by the spelling the app declares takes out the entry saved in another case.
    #expect(
        HandAddedApps.removing("com.apple.TextEdit", from: overrides)
            == ["com.google.chrome": false, "com.google.chrome#Default": true])
}
