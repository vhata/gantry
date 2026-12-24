import Foundation
import Testing

@testable import GantryCore

@Test func bundleIDsDifferingOnlyInCaseAreTheSameApp() {
    #expect(BundleID.same("com.google.Chrome", "com.google.chrome"))
    #expect(BundleID.same("NET.VHATA.GANTRY", "net.vhata.gantry"))
    #expect(BundleID.same("com.apple.Safari", "com.apple.Safari"))
}

@Test func differentBundleIDsAreDifferentApps() {
    #expect(!BundleID.same("com.google.Chrome", "com.google.Chrome.beta"))
    #expect(!BundleID.same("com.google.Chrome", ""))
}

@Test func foldingDoesNotFollowTheUsersLocale() {
    // A Turkish locale lowercases "I" to a dotless i; identifiers must not depend on that.
    #expect(BundleID.folded("COM.MICROSOFT.EDGEMAC") == "com.microsoft.edgemac")
    #expect(BundleID.same("com.vivaldi.VIVALDI", "com.vivaldi.vivaldi"))
}

@Test func aTableKeyedByBundleIDIsReadWhateverTheCase() {
    let dirs = ["com.google.Chrome": "Google/Chrome", "com.google.Chrome.beta": "Google/Chrome Beta"]
    #expect(BundleID.value(for: "com.google.chrome", in: dirs) == "Google/Chrome")
    #expect(BundleID.value(for: "COM.GOOGLE.CHROME.BETA", in: dirs) == "Google/Chrome Beta")
    #expect(BundleID.value(for: "com.google.Chrome", in: dirs) == "Google/Chrome")
    #expect(BundleID.value(for: "org.mozilla.firefox", in: dirs) == nil)
}

@Test func aSetOfBundleIDsIsSearchedWhateverTheCase() {
    #expect(BundleID.contains("net.vhata.Gantry", in: ["net.vhata.gantry", "com.apple.Safari"]))
    #expect(!BundleID.contains("org.mozilla.firefox", in: ["net.vhata.gantry"]))
}

@Test func targetsAreTheSameWhenOnlyTheBundleIDCaseDiffers() {
    #expect(Target(bundleID: "com.google.chrome").isSame(as: Target(bundleID: "com.google.Chrome")))
    #expect(
        Target(bundleID: "com.google.chrome", profile: "Profile 1")
            .isSame(as: Target(bundleID: "com.google.Chrome", profile: "Profile 1")))
}

@Test func targetsDifferByProfileExactly() {
    let chrome = Target(bundleID: "com.google.Chrome")
    #expect(!chrome.isSame(as: Target(bundleID: "com.google.Chrome", profile: "Default")))
    // Profile names are directory names the browser is given as typed, so they are not folded.
    #expect(
        !Target(bundleID: "com.google.Chrome", profile: "profile 1")
            .isSame(as: Target(bundleID: "com.google.Chrome", profile: "Profile 1")))
}

@Test func aTargetNamingThisAppIsRecognisedHoweverItIsSpelled() {
    #expect(Target(bundleID: "NET.VHATA.GANTRY").isApp("net.vhata.gantry"))
    #expect(Target(bundleID: "Net.Vhata.Gantry", profile: "Default").isApp("net.vhata.gantry"))
    #expect(!Target(bundleID: "net.vhata.gantry.helper").isApp("net.vhata.gantry"))
}

// MARK: - Target keys (pickerOverrides, pickerOrder)

@Test func targetKeysMatchWhenOnlyTheBundleIDCaseDiffers() {
    #expect(TargetKey.same("com.google.chrome", "com.google.Chrome"))
    #expect(TargetKey.same("com.google.chrome#Profile 1", "com.google.Chrome#Profile 1"))
    #expect(!TargetKey.same("com.google.Chrome#profile 1", "com.google.Chrome#Profile 1"))
    #expect(!TargetKey.same("com.google.Chrome", "com.google.Chrome#Default"))
}

@Test func aProfileNameContainingAHashIsKeptWhole() {
    #expect(TargetKey.same("com.google.chrome#A#b", "com.google.Chrome#A#b"))
    #expect(!TargetKey.same("com.google.chrome#A#b", "com.google.Chrome#A#B"))
}

@Test func aSwitchSavedInAnotherCaseStillApplies() {
    let saved = ["com.google.chrome": false, "com.google.chrome#Profile 1": true]
    #expect(TargetKey.value(for: "com.google.Chrome", in: saved) == false)
    #expect(TargetKey.value(for: "com.google.Chrome#Profile 1", in: saved) == true)
    #expect(TargetKey.value(for: "com.google.Chrome#Default", in: saved) == nil)
}

@Test func theExactSpellingWinsWhenAFileHasBoth() {
    let saved = ["com.google.chrome": false, "com.google.Chrome": true, "COM.GOOGLE.CHROME": false]
    #expect(TargetKey.value(for: "com.google.Chrome", in: saved) == true)
    // With no exact spelling the answer is still the same on every run.
    let first = TargetKey.value(for: "Com.Google.Chrome", in: ["com.google.chrome": false, "COM.GOOGLE.CHROME": true])
    #expect(first == true)
}

@Test func changingASwitchUpdatesTheSavedSpellingInsteadOfAddingASecondKey() {
    var saved = ["com.google.chrome": false, "com.apple.Safari": true]
    TargetKey.set(true, for: "com.google.Chrome", in: &saved)
    #expect(saved == ["com.google.chrome": true, "com.apple.Safari": true])
}

@Test func aNewSwitchIsSavedAsGiven() {
    var saved = ["com.apple.Safari": true]
    TargetKey.set(false, for: "com.google.Chrome#Default", in: &saved)
    #expect(saved == ["com.apple.Safari": true, "com.google.Chrome#Default": false])
}

@Test func savedKeysTakeTheSpellingOfTheInstalledApp() {
    let available = ["com.google.Chrome", "com.google.Chrome#Profile 1", "com.apple.Safari"]
    let saved = ["com.apple.safari", "com.google.chrome#Profile 1", "org.mozilla.Firefox", "com.google.CHROME"]
    #expect(
        TargetKey.respelled(saved, toMatch: available)
            == ["com.apple.Safari", "com.google.Chrome#Profile 1", "org.mozilla.Firefox", "com.google.Chrome"])
}

@Test func anOrderSavedInAnotherCaseIsStillFollowed() {
    let available = ["com.apple.Safari", "com.google.Chrome", "com.vivaldi.Vivaldi"]
    let saved = TargetKey.respelled(["com.vivaldi.vivaldi", "com.google.chrome"], toMatch: available)
    #expect(
        PickerOrder.arrange(available: available, saved: saved)
            == ["com.vivaldi.Vivaldi", "com.google.Chrome", "com.apple.Safari"])
}

@Test func reorderingDoesNotLeaveASecondCopyOfAKeySavedInAnotherCase() {
    let shown = ["com.google.Chrome", "com.apple.Safari"]
    let previous = TargetKey.respelled(
        ["com.apple.safari", "org.mozilla.firefox", "com.google.chrome"], toMatch: shown)
    #expect(
        PickerOrder.saving(shown: shown, previous: previous)
            == ["com.google.Chrome", "com.apple.Safari", "org.mozilla.firefox"])
}
