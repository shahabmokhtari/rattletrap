import Foundation
import Testing
import Workshop
@testable import PercussiveMaintenance

/// A small pretend Mac: a few apps full of generated sounds, in a temporary folder.
@MainActor final class PretendMac {
    let root = FileManager.default.temporaryDirectory.appending(path: "pretend-\(UUID().uuidString)")
    var apps: URL { root.appending(path: "Apps") }
    var support: URL { root.appending(path: "Support") }

    init(apps names: [String] = ["Alpha", "Beta", "Gamma"], sounds: Int = 30) throws {
        for (i, n) in names.enumerated() { try install(n, sounds: sounds, seed: UInt64(i + 1)) }
        try FileManager.default.createDirectory(at: apps, withIntermediateDirectories: true)
    }
    deinit { try? FileManager.default.removeItem(at: root) }

    func install(_ name: String, sounds: Int, seed: UInt64) throws {
        let dir = apps.appending(path: "\(name).app/Contents/Resources")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var r = SeededRNG(seed)
        for i in 0..<sounds {
            let hz = 60 * pow(2, Double(r.unit()) * 5), fall = 4 + Double(r.unit()) * 40, grit = r.unit(), n = 9000 + Int(r.unit() * 9000)
            let x = (0..<n).map { t in Float(sin(2 * .pi * hz * Double(t) / 48000) * exp(-Double(t) / 48000 * fall)) * (1 - grit) * 0.6 + (r.unit() - 0.5) * grit * Float(exp(-Double(t) / 48000 * fall * 2)) }
            try Exporter.write(left: x, right: x, to: dir.appending(path: "\(name.lowercased())\(i).wav"))
        }
    }
    func bench() -> Bench {
        let a = apps.path
        let b = Bench(support: support, roots: { ((try? FileManager.default.contentsOfDirectory(atPath: a)) ?? []).map { a + "/" + $0 } })
        b.audio.volume = 0
        return b
    }
}

@MainActor private func until(_ seconds: Double = 8, _ done: () -> Bool) async -> Bool {
    let end = ContinuousClock.now + .seconds(seconds)
    while ContinuousClock.now < end { if done() { return true }; try? await Task.sleep(for: .milliseconds(10)) }
    return done()
}

@MainActor @Suite(.serialized) struct BenchTests {
    @Test func firstLaunchFillsTheBench() async throws {
        let mac = try PretendMac(), b = mac.bench()
        await b.open()
        #expect(b.isReady); #expect(b.kit.parts.allSatisfy { $0 != nil }); #expect(b.library.count == 90); #expect(b.library.shelves.count == 3)
        #expect((0..<keyCount).allSatisfy { b.sound($0) != nil }); #expect(b.groove.isValid && !b.groove.isEmpty)
    }

    @Test func emptyMacSaysSoAndRecovers() async throws {
        let mac = try PretendMac(apps: []), b = mac.bench()
        await b.open()
        #expect(!b.isReady); #expect(b.notice?.isProblem == true)
        b.strike(3); b.start(); b.newParts(); b.newGroove(); b.swap(2); b.toggleKept(1); b.stop()
        #expect(!b.isRunning)
        try mac.install("Late", sounds: 1, seed: 9)
        b.take([mac.apps.appending(path: "Late.app")], at: nil)
        #expect(await until { b.isReady }); #expect(b.scope?.name == "Late"); #expect(b.kit.parts.allSatisfy { $0 != nil })
    }

    @Test func quickEditsAllSurviveAndUndoOneByOne() async throws {
        let mac = try PretendMac(), b = mac.bench()
        await b.open()
        b.clearGroove()
        let start = b.state
        b.setPeg(Peg(key: 0, velocity: 0.9), lane: 0, step: 0)
        b.setPeg(Peg(key: 12, velocity: 0.9), lane: 1, step: 5)
        b.toggleKept(7)
        b.swap(20)
        #expect(b.groove[.tones, 0]?.key == 0); #expect(b.groove[.ticks, 5]?.key == 12); #expect(b.kit.kept == [7])
        let end = b.state
        for _ in 0..<4 { b.performUndo() }
        #expect(b.state == start)
        for _ in 0..<4 { b.performRedo() }
        #expect(b.state == end)
    }

    @Test func rapidNewPartsSettleOnTheLast() async throws {
        let mac = try PretendMac(), b = mac.bench()
        await b.open()
        for _ in 0..<15 { b.newParts() }
        try await Task.sleep(for: .seconds(1))
        #expect(await until { (0..<keyCount).allSatisfy { b.sound($0) != nil } }); #expect(b.kit.parts.allSatisfy { $0 != nil })
        for k in 0..<keyCount { #expect(b.stage.parts[k].landsAt.isFinite) }
    }

    @Test func keptPartsStay() async throws {
        let mac = try PretendMac(), b = mac.bench()
        await b.open()
        b.toggleKept(4); b.toggleKept(33)
        let before = b.kit
        b.newParts()
        #expect(await until { b.kit != before })
        #expect(b.kit.parts[4] == before.parts[4]); #expect(b.kit.parts[33] == before.parts[33])
    }

    @Test func oneAppOnly() async throws {
        let mac = try PretendMac(), b = mac.bench()
        await b.open()
        let beta = b.library.shelves.first { $0.source.name == "Beta" }!.source
        b.use(only: beta)
        #expect(await until { b.scope == beta }); #expect(b.kit.parts.allSatisfy { $0?.source == beta })
        b.newParts(); try await Task.sleep(for: .milliseconds(400))
        #expect(b.kit.parts.allSatisfy { $0?.source == beta })
        b.performUndo(); b.performUndo()
        #expect(b.scope == nil)
    }

    @Test func remembersEverythingAndNoticesNewApps() async throws {
        let mac = try PretendMac()
        let a = mac.bench(); await a.open()
        a.setTempo(133); a.toggleKept(2); a.rememberNow()
        try await Task.sleep(for: .milliseconds(500))
        try mac.install("Delta", sounds: 6, seed: 40)
        let b = mac.bench(); await b.open()
        #expect(b.state == a.state); #expect(b.library.newcomers.count == 6); #expect(b.library.newcomers.first?.source.name == "Delta")
        b.tryNewcomers()
        #expect(b.kit.parts.filter { $0?.source.name == "Delta" }.count == 6); #expect(b.library.newcomers.isEmpty)
        #expect(b.kit.parts[2] == a.kit.parts[2], "a kept part is not displaced")
    }

    @Test func deletedAppsAreReplaced() async throws {
        let mac = try PretendMac()
        let a = mac.bench(); await a.open()
        a.use(only: a.library.shelves[0].source); #expect(await until { a.scope != nil })
        let gone = a.scope!; a.rememberNow()
        try await Task.sleep(for: .milliseconds(400))
        try FileManager.default.removeItem(atPath: gone.path)
        let b = mac.bench(); await b.open()
        #expect(await until { b.kit.parts.allSatisfy { $0 != nil && $0!.source != gone } && (0..<keyCount).allSatisfy { b.sound($0) != nil } })
        #expect(b.scope == nil)
    }

    @Test func appsFromElsewhereAreRemembered() async throws {
        let mac = try PretendMac(), away = try PretendMac(apps: ["Faraway"], sounds: 12)
        let a = mac.bench(); await a.open()
        a.take([away.apps.appending(path: "Faraway.app")], at: nil)
        #expect(await until { a.scope?.name == "Faraway" })
        a.rememberNow(); try await Task.sleep(for: .milliseconds(400))
        let b = mac.bench(); await b.open()
        #expect(b.scope?.name == "Faraway"); #expect(b.library.pool(b.scope).count == 12)
        let before = b.kit; b.newParts()
        #expect(await until { b.kit != before }); #expect(b.kit.parts.allSatisfy { $0?.source.name == "Faraway" })
    }

    @Test func survivesDamagedMemory() async throws {
        let mac = try PretendMac()
        try FileManager.default.createDirectory(at: mac.support, withIntermediateDirectories: true)
        for f in ["parts.json", "bench.json"] { try Data("{\"version\":3,\"par".utf8).write(to: mac.support.appending(path: f)) }
        let b = mac.bench(); await b.open()
        #expect(b.isReady)
    }

    @Test func workOrdersTravel() async throws {
        let mine = try PretendMac(), a = mine.bench(); await a.open()
        let file = mine.root.appending(path: "Mine.workorder")
        a.save(to: file)
        let theirs = try PretendMac(apps: ["Other", "Else"], sounds: 25), b = theirs.bench(); await b.open()
        b.take([file], at: nil)
        #expect(await until { b.groove == a.groove })
        #expect(b.kit.parts.allSatisfy { $0?.path.contains(theirs.root.lastPathComponent) == true })
        #expect(b.notice?.text.contains("replaced") == true)
        a.newGroove(); a.take([file], at: nil)
        #expect(await until { a.groove == b.groove })
        try Data("nonsense".utf8).write(to: file)
        let before = b.state
        b.take([file], at: nil)
        #expect(await until { b.notice?.isProblem == true }); #expect(b.state == before)
    }

    @Test func recordingWritesIntoTheGrooveAsOneChange() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open()
        b.clearGroove(); let blank = b.groove
        b.toggleRecording()
        guard b.isRunning else { return }        // no output device on this machine
        for k in [0, 11, 22, 31] { b.strike(k); try await Task.sleep(for: .milliseconds(180)) }
        #expect(await until(2) { b.groove.lanes.joined().compactMap { $0 }.count == 4 })
        b.toggleRecording(); b.stop(); b.performUndo()
        #expect(b.groove == blank)
    }

    @Test func droppedSoundGoesWhereItIsDropped() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open()
        let f = mac.root.appending(path: "loose.wav")
        try Exporter.write(left: (0..<9000).map { sin(Float($0) * 0.05) }, right: .init(repeating: 0, count: 9000), to: f)
        b.take([f], at: 17)
        #expect(await until { b.kit.parts[17]?.name == "loose" })
        try Data("x".utf8).write(to: mac.root.appending(path: "a.txt"))
        b.take([mac.root.appending(path: "a.txt")], at: 1)
        #expect(await until { b.notice?.isProblem == true })
    }
}
