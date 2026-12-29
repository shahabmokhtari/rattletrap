import AppKit
import AVFoundation
import Foundation
import SoundAnalysis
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
        #expect(await until { b.kit.parts[17]?.name == "loose" }); #expect(b.kit.kept == [17])
        b.newParts(); try await Task.sleep(for: .milliseconds(600))
        #expect(b.kit.parts[17]?.name == "loose")
        try Data("x".utf8).write(to: mac.root.appending(path: "a.txt"))
        b.take([mac.root.appending(path: "a.txt")], at: 1)
        #expect(await until { b.notice?.isProblem == true })
    }

    // MARK: Found by the bug hunt

    private func pegs(_ b: Bench) -> Int { b.groove.lanes.joined().compactMap { $0 }.count }

    @Test func aLostLibraryDoesNotCostTheBench() async throws {
        let mac = try PretendMac(), a = mac.bench(); await a.open()
        a.toggleKept(3); a.setTempo(133); a.rememberNow()
        let mine = a.state
        try await Task.sleep(for: .milliseconds(300))
        try Data("damaged".utf8).write(to: mac.support.appending(path: "parts.json"))
        let b = mac.bench(); await b.open()
        #expect(b.state == mine)
    }

    @Test func anAppDroppedDuringTheSearchStays() async throws {
        let mac = try PretendMac(sounds: 160), away = try PretendMac(apps: ["Mine"], sounds: 12), b = mac.bench()
        let opening = Task { await b.open() }
        b.take([away.apps.appending(path: "Mine.app")], at: nil)
        await opening.value
        #expect(await until { b.scope?.name == "Mine" })
        try await Task.sleep(for: .milliseconds(300))
        #expect(b.scope?.name == "Mine"); #expect(b.kit.parts.allSatisfy { $0?.source.name == "Mine" })
    }

    @Test func aFolderOfKnownAppsNeverEmptiesTheBench() async throws {
        let mac = try PretendMac(), a = mac.bench(); await a.open()
        a.take([mac.apps], at: nil)
        #expect(await until { a.scope?.name == "Apps" })
        a.rememberNow(); try await Task.sleep(for: .milliseconds(600))
        let b = mac.bench(); await b.open(); b.newParts()
        try await Task.sleep(for: .milliseconds(800))
        #expect(b.isReady); #expect(b.kit.parts.allSatisfy { $0 != nil })
    }

    @Test func undoNeverLeadsBackToNothing() async throws {
        let mac = try PretendMac(apps: []), b = mac.bench(); await b.open()
        try mac.install("Late", sounds: 5, seed: 9)
        b.take([mac.apps.appending(path: "Late.app")], at: nil)
        #expect(await until { b.isReady })
        b.performUndo()
        #expect(b.isReady)
    }

    @Test func undoTakesBackOnlyWhatWasPlayed() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open(); b.clearGroove()
        let before = b.kit, tempo = b.groove.tempo
        b.toggleRecording()
        guard b.isRunning else { return }        // no output device on this machine
        b.newParts()
        #expect(await until { b.kit != before })
        let fresh = b.kit
        b.strike(0)
        #expect(await until { pegs(b) == 1 })
        b.setTempo(tempo + 5)
        b.strike(11); b.strike(22)
        #expect(await until { pegs(b) == 3 })
        b.stop()
        b.performUndo(); #expect(pegs(b) == 1); #expect(b.groove.tempo == tempo + 5)
        b.performUndo(); #expect(pegs(b) == 1); #expect(b.groove.tempo == tempo)
        b.performUndo(); #expect(pegs(b) == 0); #expect(b.kit == fresh)
        b.performUndo(); #expect(b.kit == before)
    }

    @Test func theLastAppAskedForWins() async throws {
        let mac = try PretendMac(sounds: 60), b = mac.bench(); await b.open()
        func source(_ n: String) -> Source { b.library.shelves.first { $0.source.name == n }!.source }
        await b.library.hear(b.library.pool(source("Beta")))
        b.use(only: source("Alpha")); await Task.yield(); b.use(only: source("Beta"))
        #expect(await until { b.scope?.name == "Beta" })
        try await Task.sleep(for: .seconds(2))
        #expect(b.scope?.name == "Beta")
    }

    @Test func theMachineKeepsMovingAfterTheOutputChanges() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open(); b.start()
        guard b.isRunning else { return }
        #expect(await until { b.stage.playhead >= 0 })
        b.audio.engine.stop()
        try await Task.sleep(for: .milliseconds(100))
        NotificationCenter.default.post(name: .AVAudioEngineConfigurationChange, object: b.audio.engine)
        try await Task.sleep(for: .milliseconds(200))
        let at = b.stage.playhead
        #expect(await until(3) { b.stage.playhead != at })
        b.stop()
    }

    @Test func foldersWithOneNameLiveSideBySide() async throws {
        let mac = try PretendMac(), one = try PretendMac(apps: ["X"], sounds: 6), two = try PretendMac(apps: ["Y"], sounds: 6), b = mac.bench(); await b.open()
        for m in [one, two] {
            b.take([m.apps], at: nil)
            #expect(await until { b.scope?.path == m.apps.resolvingSymlinksInPath().path })
        }
        #expect(b.library.shelves.filter { $0.source.name == "Apps" }.count == 2); #expect(b.library.parts.count == 102)
    }

    @Test func aStrangeGrooveNameCannotLeaveItsFolder() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open()
        for name in ["../../../Documents/My Song", "a/b:c", "..", ""] {
            var g = b.groove; g.name = name
            let f = mac.root.appending(path: "in.workorder")
            try WorkOrder(groove: g, kit: b.kit, scope: nil).encoded().write(to: f)
            b.openWorkOrder(f)
            #expect(await until { b.groove.name == name })
            let u = try #require(Panels.letter(b)), folder = u.deletingLastPathComponent()
            #expect(folder.lastPathComponent.hasPrefix("Shared ")); #expect(u.pathExtension == "workorder")
            #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 1)
            try FileManager.default.removeItem(at: folder)
        }
    }

    @Test func newSoundsChangesEvenATinyKitOrSaysWhy() async throws {
        let mac = try PretendMac(apps: ["Four"], sounds: 4), b = mac.bench(); await b.open()
        for _ in 0..<5 {
            let before = b.kit
            b.newParts()
            #expect(await until { b.kit != before })
        }
        let one = try PretendMac(apps: ["One"], sounds: 1), c = one.bench(); await c.open()
        c.newParts()
        #expect(await until { c.notice != nil }); #expect(c.isReady)
    }

    @Test func everyLabelReadsLikeEnglish() throws {
        let labels = try SNClassifySoundRequest(classifierIdentifier: .version1).knownClassifications.map { $0.replacingOccurrences(of: "_", with: " ") }
        #expect(Set(Plain.special.keys).subtracting(labels).isEmpty)       // a label with a typo would never be used
        for l in labels {
            let w = Plain.words(l)
            #expect(w.split(separator: " ").count <= 4, "\(w)")
            #expect(!w.hasPrefix("a a") && !w.hasPrefix("a e") && !w.hasPrefix("a i") && !w.hasPrefix("a o"), "\(w)")
        }
    }

    @Test func aKeptSoundNeverChangesPitch() async throws {
        let mac = try PretendMac(apps: ["Few"], sounds: 3), b = mac.bench(); await b.open()
        for k in [13, 18, 24] { b.toggleKept(k) }
        let kept = [13, 18, 24].map { b.sound($0) }
        #expect(kept.allSatisfy { $0 != nil })
        for _ in 0..<6 {
            let before = b.kit
            b.newParts()
            #expect(await until { b.kit != before })
            try await Task.sleep(for: .milliseconds(150))
            for (k, was) in zip([13, 18, 24], kept) { #expect(b.sound(k)?.ratio == was?.ratio); #expect(b.sound(k)?.cam.marks == was?.cam.marks) }
        }
    }

    @Test func aWorkOrderWinsOverNewSoundsStillOnTheirWay() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open()
        let file = mac.root.appending(path: "mine.workorder"), saved = b.kit.parts
        b.save(to: file); b.newGroove()
        b.newParts(); b.openWorkOrder(file)
        try await Task.sleep(for: .seconds(1.2))
        #expect(b.kit.parts == saved)
        b.newGroove(); let end = b.state
        b.newParts(); b.performUndo()
        try await Task.sleep(for: .seconds(1)); #expect(b.undo.canRedo)
        b.performRedo(); #expect(b.state == end)
    }

    @Test func theLastAppDroppedWins() async throws {
        let mac = try PretendMac(), big = try PretendMac(apps: ["Big"], sounds: 220), small = try PretendMac(apps: ["Small"], sounds: 4), b = mac.bench(); await b.open()
        b.take([big.apps.appending(path: "Big.app")], at: nil); b.take([small.apps.appending(path: "Small.app")], at: nil)
        #expect(await until { b.scope?.name == "Small" })
        #expect(await until { b.library.shelves.contains { $0.source.name == "Big" } })
        try await Task.sleep(for: .seconds(1))
        #expect(b.scope?.name == "Small"); #expect(b.isStripping == nil)
    }

    @Test func aFolderDroppedDuringTheSearchLeavesNewSoundsWorking() async throws {
        let mac = try PretendMac(sounds: 120), b = mac.bench()
        let opening = Task { await b.open() }
        b.take([mac.apps], at: nil)
        await opening.value
        try await Task.sleep(for: .milliseconds(800))
        let before = b.kit
        b.newParts()
        #expect(await until { b.kit != before })
    }

    @Test func aMutedRowStaysMutedUntilAskedFor() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open()
        b.toggleMute(.thuds)
        #expect(b.groove.isMuted(.thuds)); #expect(b.stage.muted[3]); #expect(!b.stage.muted[0])
        b.newGroove(); #expect(b.groove.isMuted(.thuds))
        let file = mac.root.appending(path: "muted.workorder"); b.save(to: file)
        b.toggleMute(.thuds); #expect(b.groove.mutes == nil)
        b.performUndo(); #expect(b.groove.isMuted(.thuds))
        b.performRedo(); #expect(!b.groove.isMuted(.thuds))
        b.openWorkOrder(file); #expect(await until { b.groove.isMuted(.thuds) })
        for f in Family.allCases where f != .thuds { b.toggleMute(f) }
        #expect(!b.groove.isAudible); #expect(!b.groove.isEmpty)
    }

    @Test func aKeptKeySwappedByHandKeepsItsPitch() async throws {
        let mac = try PretendMac(apps: ["Few"], sounds: 3), b = mac.bench(); await b.open()
        b.toggleKept(19); b.swap(19)
        try await Task.sleep(for: .milliseconds(300))
        #expect(b.kit.kept.contains(19))
        let was = try #require(b.sound(19)), path = b.kit.parts[19]!.path
        for k in 10..<19 where b.kit.parts[k]?.path == path { b.swap(k) }
        try await Task.sleep(for: .milliseconds(500))
        #expect(b.kit.parts[19]?.path == path)
        #expect(b.sound(19)?.ratio == was.ratio, "kept, swapped sound changed pitch")
    }
    @Test func placingOnAKeptKeyBeatsNewSounds() async throws {
        let mac = try PretendMac(sounds: 60), b = mac.bench(); await b.open()
        b.toggleKept(4); try await Task.sleep(for: .milliseconds(100))
        let present = Set(b.kit.parts.compactMap { $0?.path }), other = b.library.parts.first { !present.contains($0.path) }!, before = b.kit
        b.newParts(); try await Task.sleep(for: .milliseconds(3)); #expect(b.kit == before, "too late"); b.mount(other, on: 4)
        #expect(b.kit.parts[4] == other)
        #expect(await until { b.kit.parts[5] != before.parts[5] || b.undo.undoActionName == "New Sounds" })
        try await Task.sleep(for: .milliseconds(500))
        #expect(b.kit.parts[4] == other, "placed sound overwritten by New Sounds")
    }
    @Test func placingOnAKeptKeyBeatsUseOnly() async throws {
        let mac = try PretendMac(sounds: 60), b = mac.bench(); await b.open()
        b.toggleKept(4); try await Task.sleep(for: .milliseconds(100))
        let present = Set(b.kit.parts.compactMap { $0?.path }), other = b.library.parts.first { !present.contains($0.path) }!
        b.use(only: b.library.shelves.first { $0.source.name == "Beta" }!.source); try await Task.sleep(for: .milliseconds(3)); #expect(b.scope == nil, "too late"); b.mount(other, on: 4)
        #expect(await until { b.scope?.name == "Beta" })
        #expect(b.kit.parts[4] == other, "placed sound overwritten by Use Only")
    }
    @Test func newSoundsAfterUseOnlyIsNotLost() async throws {
        let mac = try PretendMac(sounds: 160), b = mac.bench(); await b.open()
        let beta = b.library.shelves.first { $0.source.name == "Beta" }!.source
        await b.library.hear(b.library.pool(beta))
        b.newParts(); b.use(only: beta)
        #expect(await until { b.scope == beta })
        let first = b.kit; b.newParts()
        try await Task.sleep(for: .seconds(4))
        #expect(b.kit != first, "New Sounds asked for in the new app did nothing")
    }
    @Test func aDamagedWorkOrderCancelsNothing() async throws {
        let mac = try PretendMac(), big = try PretendMac(apps: ["Big"], sounds: 120), b = mac.bench(); await b.open()
        let f = mac.root.appending(path: "bad.workorder"); try Data("x".utf8).write(to: f)
        let before = b.kit
        b.newParts(); b.openWorkOrder(f)
        try await Task.sleep(for: .seconds(2))
        #expect(b.kit != before, "New Sounds was dropped for a file that could not be opened")
        b.take([big.apps.appending(path: "Big.app")], at: nil); b.openWorkOrder(f)
        try await Task.sleep(for: .seconds(4))
        #expect(b.scope?.name == "Big", "the dropped app was forgotten")
    }
    @Test func placingADeletedSoundLeavesNoDeadKey() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open()
        let present = Set(b.kit.parts.compactMap { $0?.path }), gone = b.library.parts.first { !present.contains($0.path) }!
        try FileManager.default.removeItem(atPath: gone.path)
        b.mount(gone, on: 4); try await Task.sleep(for: .milliseconds(400))
        #expect(b.kit.parts[4] != nil, "empty after placing"); #expect(b.notice != nil, "silent")
        let before = b.kit
        b.newParts(); #expect(await until { b.kit != before }); try await Task.sleep(for: .milliseconds(400))
        #expect(b.kit.parts[4] != nil, "New Sounds leaves it empty")
        #expect(!b.kit.kept.contains(4), "whoever is standing in was not chosen by hand")
        b.toggleKept(4); #expect(b.kit.kept.contains(4)); b.toggleKept(4); #expect(!b.kit.kept.contains(4))
        b.rememberNow(); let c = mac.bench(); await c.open()
        #expect(c.kit.parts[4] != nil, "still empty after a restart")
    }
    @Test func aLooseSoundDroppedDuringTheSearchWaits() async throws {
        let mac = try PretendMac(sounds: 160), b = mac.bench()
        let f = mac.root.appending(path: "loose.wav")
        try Exporter.write(left: (0..<9000).map { sin(Float($0) * 0.05) }, right: .init(repeating: 0, count: 9000), to: f)
        let opening = Task { await b.open() }
        b.take([f], at: 4); await opening.value
        try await Task.sleep(for: .milliseconds(500))
        #expect(b.kit.parts.compactMap { $0 }.count == 40, "\(b.kit.parts.compactMap { $0 }.count) keys filled")
    }
    @Test func aSoundNeverReplacesAKeptOneByItself() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open()
        for k in 0..<keyCount { b.toggleKept(k) }
        let f = mac.root.appending(path: "loose.wav"), was = b.kit.parts[0]
        try Exporter.write(left: (0..<9000).map { sin(Float($0) * 0.05) }, right: .init(repeating: 0, count: 9000), to: f)
        b.take([f], at: nil); try await Task.sleep(for: .milliseconds(600))
        #expect(b.kit.parts[0] == was, "kept key 0 overwritten")
    }
    @Test func noTwoKeysHoldTheSameCopy() async throws {
        let mac = try PretendMac(apps: ["Few"], sounds: 3), b = mac.bench(); await b.open()
        let ps = b.library.parts, x = ps[0], y = ps[1]
        for k in 10..<20 { b.mount(y, on: k); b.toggleKept(k) }
        for k in 10...12 { b.mount(x, on: k) }
        for _ in 0..<40 where b.kit.parts[12] == x { b.swap(12) }
        b.mount(x, on: 13); b.mount(x, on: 12)
        #expect(b.kit.copy(12) != b.kit.copy(13), "two keys, one copy \(b.kit.copy(12))")
    }
    @Test func anOvertakenDropSaysSo() async throws {
        let mac = try PretendMac(), big = try PretendMac(apps: ["Big"], sounds: 120), b = mac.bench(); await b.open()
        b.setTempo(b.groove.tempo + 3)
        b.take([big.apps.appending(path: "Big.app")], at: nil); b.performUndo()
        try await Task.sleep(for: .seconds(3))
        #expect(b.scope?.name == "Big" || b.notice != nil, "drop ignored without a word")
    }
    @Test func newcomersWithNoRoomSaySo() async throws {
        let mac = try PretendMac(), a = mac.bench(); await a.open()
        for k in 0..<keyCount { a.toggleKept(k) }
        a.rememberNow(); try await Task.sleep(for: .milliseconds(500)); try mac.install("Delta", sounds: 6, seed: 40)
        let b = mac.bench(); await b.open(); #expect(b.library.newcomers.count == 6)
        b.tryNewcomers()
        #expect(b.notice != nil, "nothing happened, nothing said"); #expect(!b.undo.canUndo, "an undo step that does nothing")
    }
    final class FakeWindow: NSWindow {
        var full = false
        override var styleMask: NSWindow.StyleMask { get { full ? super.styleMask.union(.fullScreen) : super.styleMask } set { super.styleMask = newValue } }
    }
    @Test func theWindowGetsItsSmallestSizeBack() async throws {
        let w = FakeWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 600), styleMask: [.titled, .resizable], backing: .buffered, defer: true)
        w.isReleasedWhenClosed = false; w.identifier = .init("bench"); w.contentMinSize.width = 820
        guard NSApp.windows.first(where: { $0.identifier?.rawValue == "bench" }) === w else { Issue.record("no window"); return }
        let d = Drawer(); d.slide(open: true); try await Task.sleep(for: .seconds(1))
        w.full = true; Drawer.entersFullScreen(w); d.slide(open: false); w.full = false; Drawer.leftFullScreen()
        #expect(!d.isShown)
        #expect(w.contentMinSize.width == 820, "min \(w.contentMinSize.width) frame \(w.frame.width)")
        w.identifier = nil
    }
}
