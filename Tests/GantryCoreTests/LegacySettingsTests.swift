import Foundation
import Testing

@testable import GantryCore

private func scratch() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("gantry-legacy-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

@Test func oldSettingsAreCopiedWhenThereAreNoneYet() throws {
    let root = try scratch()
    defer { try? FileManager.default.removeItem(at: root) }
    let legacy = root.appendingPathComponent("Switchyard/config.json")
    let current = root.appendingPathComponent("Gantry/config.json")
    try FileManager.default.createDirectory(at: legacy.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(#"{"stripTracking":false}"#.utf8).write(to: legacy)

    #expect(try LegacySettings.copy(from: legacy, to: current))
    #expect(try Data(contentsOf: current) == Data(#"{"stripTracking":false}"#.utf8))
    // The old file stays, and a second launch does not copy again.
    #expect(FileManager.default.fileExists(atPath: legacy.path))
    #expect(try !LegacySettings.copy(from: legacy, to: current))
}

@Test func existingSettingsAreNeverReplacedByOldOnes() throws {
    let root = try scratch()
    defer { try? FileManager.default.removeItem(at: root) }
    let legacy = root.appendingPathComponent("old.json")
    let current = root.appendingPathComponent("config.json")
    try Data("old".utf8).write(to: legacy)
    try Data("current".utf8).write(to: current)

    #expect(try !LegacySettings.copy(from: legacy, to: current))
    #expect(try Data(contentsOf: current) == Data("current".utf8))
}

@Test func nothingIsCopiedWhenThereAreNoOldSettings() throws {
    let root = try scratch()
    defer { try? FileManager.default.removeItem(at: root) }
    let current = root.appendingPathComponent("Gantry/config.json")

    #expect(try !LegacySettings.copy(from: root.appendingPathComponent("Switchyard/config.json"), to: current))
    #expect(!FileManager.default.fileExists(atPath: current.path))
}
