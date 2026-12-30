import SwiftUI
import AppKit
import AVFoundation
import Foundation
import MetalKit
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

/// Swap, and wait: a sound nobody has listened to yet is listened to first.
@MainActor private func another(_ b: Bench, _ k: Int) async { let was = b.kit.parts[k]; b.swap(k); _ = await until(30) { b.kit.parts[k] != was } }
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
        await another(b, 20)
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
        // On another Mac the sender's apps are not there.
        let away = mine.root.appending(path: "Away")
        try FileManager.default.moveItem(at: mine.apps, to: away)
        b.take([file], at: nil)
        #expect(await until { b.groove == a.groove })
        #expect(b.kit.parts.allSatisfy { $0?.path.contains(theirs.root.lastPathComponent) == true })
        #expect(b.notice?.text.contains("replaced") == true)
        try FileManager.default.moveItem(at: away, to: mine.apps)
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
        let mac = try PretendMac(), one = try PretendMac(apps: ["X", "Xx"], sounds: 6), two = try PretendMac(apps: ["Y", "Yy"], sounds: 6), b = mac.bench(); await b.open()
        let before = b.library.parts.count
        for m in [one, two] {
            b.take([m.apps], at: nil)
            #expect(await until(30) { b.scope?.path == m.apps.resolvingSymlinksInPath().path })
        }
        #expect(b.library.shelves.filter { $0.source.name == "Apps" }.count == 2)
        #expect(Set(b.library.shelves.map(\.source.name)).isSuperset(of: ["X", "Xx", "Y", "Yy"])); #expect(b.library.parts.count == before + 24)
    }

    /// Whether or not this Mac knew it.
    @Test func aFolderWithNothingButOneAppIsThatApp() async throws {
        let mac = try PretendMac(), one = try PretendMac(apps: ["X"], sounds: 6), b = mac.bench(); await b.open()
        b.take([one.apps], at: nil); #expect(await until(30) { b.scope?.name == "X" })
        #expect(!b.library.shelves.contains { $0.source.name == "Apps" })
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

    private func loose(_ mac: PretendMac, _ name: String = "loose", tone: Float = 0.05) throws -> URL {
        let f = mac.root.appending(path: "\(name).wav")
        try Exporter.write(left: (0..<9000).map { sin(Float($0) * tone) }, right: .init(repeating: 0, count: 9000), to: f)
        return f
    }

    @Test func aBadFileDoesNotCancelAGoodOne() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open()
        let good = mac.root.appending(path: "good.workorder"), bad = mac.root.appending(path: "bad.workorder")
        b.save(to: good); try Data("x".utf8).write(to: bad)
        let groove = b.groove
        b.newGroove()
        b.take([good], at: nil); b.take([bad], at: nil)
        #expect(await until { b.groove == groove })
    }

    @Test func anEmptyFolderDoesNotCancelAnApp() async throws {
        let mac = try PretendMac(), big = try PretendMac(apps: ["Big"], sounds: 60), b = mac.bench(); await b.open()
        let empty = mac.root.appending(path: "Empty")
        try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        b.take([big.apps.appending(path: "Big.app")], at: nil); b.take([empty], at: nil)
        #expect(await until(8) { b.scope?.name == "Big" })
    }

    @Test func aDroppedSoundComesBackWithItsWorkOrder() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open()
        b.take([try loose(mac)], at: 17)
        #expect(await until { b.kit.parts[17]?.name == "loose" })
        let file = mac.root.appending(path: "own.workorder"), saved = b.kit.parts
        b.save(to: file); b.newParts()
        // Not on the bench any more, so it has to be found where it was.
        b.toggleKept(17); b.swap(17)
        #expect(await until { b.kit.parts[17]?.name != "loose" })
        b.openWorkOrder(file)
        #expect(await until { b.kit.parts == saved })
        #expect(b.notice?.isProblem == false)
    }

    @Test func playOnlyALooseSoundSaysWhyNot() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open()
        b.take([try loose(mac)], at: 17)
        #expect(await until { b.kit.parts[17]?.name == "loose" && b.sound(17) != nil })
        try await Task.sleep(for: .milliseconds(200)); b.say(nil, for: nil)
        let was = b.kit
        b.newParts(); b.use(only: b.kit.parts[17]!.source)
        #expect(b.notice != nil)
        #expect(await until { b.kit != was })   // and New Sounds still goes ahead
        #expect(b.scope == nil)
    }

    @Test func newcomersStayWhenNewSoundsWereOnTheirWay() async throws {
        let mac = try PretendMac(sounds: 60), a = mac.bench(); await a.open()
        a.rememberNow(); try await Task.sleep(for: .milliseconds(500))
        try mac.install("Delta", sounds: 6, seed: 40)
        let b = mac.bench(); await b.open()
        func here() -> Int { b.kit.parts.filter { $0?.source.name == "Delta" }.count }
        b.newParts(); b.tryNewcomers()
        #expect(here() == 6)
        try await Task.sleep(for: .seconds(1.5))
        #expect(here() == 6)
    }

    @Test func aStandInComesFromTheAppBeingPlayed() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open()
        let beta = try #require(b.library.shelves.first { $0.source.name == "Beta" }).source
        b.use(only: beta); #expect(await until { b.scope == beta }); try await Task.sleep(for: .milliseconds(300))
        for i in 0..<3 {
            let p = b.library.pool(beta)[i * 3]
            try FileManager.default.removeItem(atPath: p.path); b.mount(p, on: 11 + i)
            try await Task.sleep(for: .milliseconds(400))
        }
        #expect(b.kit.parts.allSatisfy { $0?.source == beta })
    }

    @Test func clearingTheGrooveKeepsMutes() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open()
        b.toggleMute(.ticks); b.clearGroove()
        #expect(b.groove.isMuted(.ticks)); #expect(b.groove.isEmpty)
    }

    @Test func aKeptSoundThatIsGoneAtLaunchIsMentioned() async throws {
        let mac = try PretendMac(), a = mac.bench(); await a.open()
        let f = try loose(mac); a.take([f], at: 17)
        #expect(await until { a.kit.parts[17]?.name == "loose" })
        a.rememberNow(); try await Task.sleep(for: .milliseconds(500))
        try FileManager.default.removeItem(at: f)
        let b = mac.bench(); await b.open()
        #expect(await until { b.notice?.isProblem == true })
        #expect(b.kit.parts[17] != nil)
    }

    @Test func severalSoundsDroppedAtOnceAllLand() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open()
        let bad = mac.root.appending(path: "bad.wav"); try Data("x".utf8).write(to: bad)
        let was = b.kit
        b.take([try loose(mac, "one"), try loose(mac, "two", tone: 0.2), bad], at: 17)
        #expect(await until { b.notice?.text.contains("2 of 3") == true })
        #expect(b.kit.parts[17]?.name == "one"); #expect(b.kit.parts.contains { $0?.name == "two" })
        b.performUndo(); #expect(b.kit == was)
    }

    @Test func aNewPegPlaysWhatWasLastHitByHand() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open(); b.clearGroove()
        b.strike(6)
        for s in 0..<Groove.steps { b.setPeg(Peg(key: 2, velocity: 1), lane: 0, step: s) }
        b.start()
        guard b.isRunning else { return }        // no output device on this machine
        #expect(await until { b.stage.parts[2].struckAt > 0 })
        #expect(b.partForLane(0) == 6)
        b.stop()
    }

    @Test func nobodyWaitsForADiscThatNeverLands() async {
        // Files deleted while the tones were ringing in used to bring the app down here.
        #expect(await Bench.pause(until: .infinity) == false); #expect(await Bench.pause(until: .nan) == false)
        #expect(await Bench.pause(until: -100)); #expect(await Bench.pause(until: AudioEngine.now + 0.02))
    }

    @Test func droppingTheSameAppAgainIsTheLastWord() async throws {
        let mac = try PretendMac(), big = try PretendMac(apps: ["Big"], sounds: 200), small = try PretendMac(apps: ["Small"], sounds: 30), b = mac.bench(); await b.open()
        let s = small.apps.appending(path: "Small.app")
        b.take([s], at: nil); #expect(await until { b.scope?.name == "Small" }); try await Task.sleep(for: .milliseconds(300))
        b.take([big.apps.appending(path: "Big.app")], at: nil); b.take([s], at: nil)
        #expect(await until(20) { b.library.shelves.contains { $0.source.name == "Big" } })
        try await Task.sleep(for: .seconds(1))
        #expect(b.scope?.name == "Small")
    }

    @Test func aWorkOrderFindsADroppedSoundInTheHomeFolder() async throws {
        let mac = try PretendMac(), a = mac.bench(); await a.open()
        let home = mac.root.resolvingSymlinksInPath().path
        setenv("CFFIXED_USER_HOME", home, 1); defer { unsetenv("CFFIXED_USER_HOME") }
        try #require(NSHomeDirectory() == home)
        a.take([try loose(mac)], at: 17); #expect(await until { a.kit.parts[17]?.name == "loose" })
        #expect(a.workOrder().parts[17]?.path == "loose.wav")   // the way there names the person and stays here
        let file = mac.root.appending(path: "own.workorder"), saved = a.kit.parts
        a.save(to: file); a.toggleKept(17); a.swap(17)
        #expect(await until { a.kit.parts[17]?.name != "loose" })
        a.rememberNow(); try await Task.sleep(for: .milliseconds(400))
        let b = mac.bench(); await b.open()                      // also after the app has been closed
        b.openWorkOrder(file)
        #expect(await until { b.kit.parts == saved })
    }

    @Test func aWorkOrderWaitsForTheFirstSearch() async throws {
        let theirs = try PretendMac(apps: ["Other"], sounds: 60), a = theirs.bench(); await a.open()
        let file = theirs.root.appending(path: "o.workorder"); a.save(to: file)
        for p in a.library.parts where p.path != a.kit.parts[20]!.path { try FileManager.default.removeItem(atPath: p.path) }
        let mac = try PretendMac(sounds: 160), b = mac.bench()
        let opening = Task { await b.open() }
        try await Task.sleep(for: .milliseconds(20))
        b.take([file], at: nil); await opening.value
        #expect(await until { b.groove == a.groove })
        #expect(Set(b.kit.parts.compactMap { $0?.path }).count > 20)
    }

    @Test func droppingMoreThanFitsSaysWhatHappened() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open()
        let files = try (0..<44).map { try loose(mac, "l\($0)", tone: 0.02 + 0.01 * Float($0)) }
        b.take(files, at: nil)
        #expect(await until(10) { b.notice?.text.contains("40 of 44") == true })
        #expect(b.notice?.text.contains("no free key") == true)
        let x = mac.root.appending(path: "x.workorder"), y = mac.root.appending(path: "y.workorder")
        b.save(to: x); b.newGroove(); b.save(to: y)
        b.take([x, y], at: nil)
        #expect(await until { b.notice?.text.contains("Only this one") == true })
    }

    @Test func onlyCopiesCarryPunchMarks() async throws {
        let mac = try PretendMac(apps: ["Few"], sounds: 3), b = mac.bench(); await b.open()
        let first = try #require((0..<keyCount).first { b.kit.copy($0) == 0 })
        b.toggleKept(first)
        let bed = try #require(BedRenderer(stage: b.stage, view: MTKView()))
        #expect(await until { (0..<keyCount).allSatisfy { b.stage.parts[$0].hasCam } })
        let discs = bed.build(at: AudioEngine.now + 60).filter { $0.kind == 3 }
        #expect(discs.map { Int($0.kept) } == (0..<keyCount).map(b.kit.copy))
        #expect(discs.contains { $0.kept > 0 })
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
        // Command-Z takes back the new sounds, which have not come yet, and nothing else.
        try await Task.sleep(for: .seconds(1)); #expect(b.state == end); #expect(b.undo.undoActionName == "New Groove")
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
        b.toggleKept(19); await another(b, 19)
        try await Task.sleep(for: .milliseconds(300))
        #expect(b.kit.kept.contains(19))
        let was = try #require(b.sound(19)), path = b.kit.parts[19]!.path
        for k in 10..<19 where b.kit.parts[k]?.path == path { await another(b, k) }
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
        for _ in 0..<40 where b.kit.parts[12] == x { await another(b, 12) }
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

/// What happens when requests overlap. Most of these were found by a bug hunt; the last one keeps looking.
@MainActor @Suite(.serialized) struct Overlaps {
    private func wav(_ f: URL, tone: Float, n: Int = 9000) throws -> URL {
        try FileManager.default.createDirectory(at: f.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Exporter.write(left: (0..<n).map { sin(Float($0) * tone) }, right: .init(repeating: 0, count: n), to: f)
        return f
    }
    private func fresh(_ mac: PretendMac, _ support: String) -> Bench {
        let a = mac.apps.path
        let b = Bench(support: mac.root.appending(path: support), roots: { ((try? FileManager.default.contentsOfDirectory(atPath: a)) ?? []).map { a + "/" + $0 } })
        b.audio.volume = 0
        return b
    }

    private func healthy(_ b: Bench, _ what: String) {
        #expect(b.kit.parts.allSatisfy { $0 != nil }, "\(what): empty key")
        #expect((0..<keyCount).allSatisfy { b.sound($0) != nil }, "\(what): silent key")
        #expect((0..<keyCount).allSatisfy { b.stage.parts[$0].landsAt.isFinite && b.stage.parts[$0].hasCam && b.stage.parts[$0].looseAt == nil }, "\(what): disc in the air")
        for f in Family.allCases { for s in 0..<Groove.steps where b.stage.pegs[f.rawValue][s] != b.groove[f, s] { Issue.record("\(what): peg differs") } }
        #expect((0..<keyCount).allSatisfy { b.stage.parts[$0].kept == b.kit.kept.contains($0) }, "\(what): kept differs")
        #expect((0..<keyCount).allSatisfy { b.stage.cams[$0].marks == b.sound($0)?.cam.marks }, "\(what): marks differ")
        if let p = b.plate { #expect(b.kit.parts[p.key] == p.part, "\(what): headline names another sound") }
    }

    // An app dropped AFTER a work order, both during the first search: the app was the last thing asked for.
    @Test func anAppAfterAWaitingOrderWins() async throws {
        let mac = try PretendMac(sounds: 200), a = mac.bench(); await a.open()
        let file = mac.root.appending(path: "o.workorder"); a.save(to: file)
        let away = try PretendMac(apps: ["Mine"], sounds: 12), b = fresh(mac, "S2")
        let opening = Task { await b.open() }
        try await Task.sleep(for: .milliseconds(20))
        try #require(b.library.phase == .looking, "probe too late")
        b.take([file], at: nil); b.take([away.apps.appending(path: "Mine.app")], at: nil)
        await opening.value
        try await Task.sleep(for: .seconds(2))
        #expect(b.scope?.name == "Mine", "scope \(b.scope?.name ?? "nil"), groove is the order's: \(b.groove == a.groove)")
    }

    // A friend's order, opened during the first search on a bench that a dropped app has already filled.
    @Test(arguments: [false, true]) func aFriendsOrderWaitsForTheWholeSearch(appFirst: Bool) async throws {
        let theirs = try PretendMac(apps: ["Other"], sounds: 60), a = theirs.bench(); await a.open()
        let file = theirs.root.appending(path: "o.workorder"); a.save(to: file)
        for p in a.library.parts { try FileManager.default.removeItem(atPath: p.path) }
        let mac = try PretendMac(sounds: 1500), away = try PretendMac(apps: ["Mine"], sounds: 3), b = mac.bench()
        let opening = Task { await b.open() }
        #expect(await until { b.library.phase == .looking })
        if appFirst { b.take([away.apps.appending(path: "Mine.app")], at: nil); #expect(await until(20) { b.isReady }) }
        try #require(b.library.phase == .looking, "probe too late")
        b.take([file], at: nil)
        await opening.value
        #expect(await until { b.groove == a.groove }); try await Task.sleep(for: .seconds(1))
        let different = Set(b.kit.parts.compactMap { $0?.path }).count
        #expect(different > 20)
    }

    // Two files with one name and one length in two folders at home.
    @Test func twoLooseSoundsWithOneName() async throws {
        let mac = try PretendMac(), a = mac.bench(); await a.open()
        let home = mac.root.resolvingSymlinksInPath().path
        setenv("CFFIXED_USER_HOME", home, 1); defer { unsetenv("CFFIXED_USER_HOME") }
        try #require(NSHomeDirectory() == home)
        let x = try wav(mac.root.appending(path: "KitA/kick.wav"), tone: 0.02), y = try wav(mac.root.appending(path: "KitB/kick.wav"), tone: 0.3)
        a.take([x], at: 17); #expect(await until { a.kit.parts[17]?.path.hasSuffix("KitA/kick.wav") == true })
        a.take([y], at: 31); #expect(await until { a.kit.parts[31]?.path.hasSuffix("KitB/kick.wav") == true })
        try await Task.sleep(for: .milliseconds(400))
        try #require(a.kit.parts[17]!.bytes == a.kit.parts[31]!.bytes)
        let file = mac.root.appending(path: "own.workorder"), saved = a.kit.parts.map { $0?.path }
        a.save(to: file)
        a.openWorkOrder(file); try await Task.sleep(for: .seconds(1))
        let now = a.kit.parts.map { $0?.path }
        #expect(now[17] == saved[17], "17 now \(now[17] ?? "")"); #expect(now[31] == saved[31], "31 now \(now[31] ?? "")")
    }

    @Test func badFilesDoNotUseUpKeys() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open()
        let bad = try (0..<3).map { i in let u = mac.root.appending(path: "bad\(i).wav"); try Data("x".utf8).write(to: u); return u }
        let good = try (0..<41).map { try wav(mac.root.appending(path: "l\($0).wav"), tone: 0.02 + 0.01 * Float($0)) }
        b.take(bad + good, at: nil)
        #expect(await until(10) { b.notice?.text.contains("of 44") == true })
        let free = keyCount - b.kit.kept.count
        #expect(free == 0 || b.notice?.text.contains("no free key") != true, "\(free) keys free, yet: \(b.notice?.text ?? "")")
    }

    @Test func anOrderDroppedWithASound() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open()
        let x = mac.root.appending(path: "x.workorder"); b.save(to: x); b.newGroove()
        b.take([x, try wav(mac.root.appending(path: "l.wav"), tone: 0.1)], at: nil)
        #expect(await until { b.notice?.text.contains("sounds were on this Mac") == true })
        #expect(b.notice?.text.contains("Only one work order") != true, "\(b.notice?.text ?? "")")
    }

    // Swapping or placing while recording is not playing.
    @Test func placingWhileRecordingWritesNoPeg() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open(); b.clearGroove()
        b.toggleRecording()
        try #require(b.isRunning, "no output device")
        try await Task.sleep(for: .milliseconds(200))
        b.swap(5); try await Task.sleep(for: .milliseconds(700))
        #expect(b.groove.isEmpty, "Swap wrote \(b.groove.lanes.joined().compactMap { $0 }.count) peg(s); undo says \(b.undo.undoActionName)")
        b.take([try wav(mac.root.appending(path: "l.wav"), tone: 0.1)], at: 12); try await Task.sleep(for: .milliseconds(900))
        #expect((0..<Groove.steps).allSatisfy { b.groove[.ticks, $0] == nil }, "drop wrote a peg")
        b.stop()
    }

    // Anything at all, in pools of every size, then all the way back and forth.
    @Test(arguments: [1, 12, 60]) func anythingInAnyOrder(sounds: Int) async throws {
        let mac = try PretendMac(apps: sounds == 60 ? ["Alpha", "Beta"] : ["Few"], sounds: sounds), b = mac.bench(); await b.open()
        let away = try PretendMac(apps: ["Mine"], sounds: 12)
        let order = mac.root.appending(path: "o.workorder"); b.save(to: order)
        let stray = try wav(mac.root.appending(path: "stray.wav"), tone: 0.09)
        for seed in 0..<2 {
            var r = SeededRNG(UInt64(sounds * 100 + seed))
            var said: [String] = []
            func n(_ k: Int) -> Int { Int(r.next() % UInt64(k)) }
            for _ in 0..<60 {
                let k = n(keyCount), what = n(17); said.append("\(what)")
                switch what {
                case 0, 1: b.newParts()
                case 2: b.swap(k)
                case 3: b.toggleKept(k)
                case 4: b.strike(k)
                case 5, 6: b.performUndo()
                case 7: b.performRedo()
                case 8: b.newGroove()
                case 9: let l = Family.of(key: k).rawValue; b.setPeg(Peg(key: b.partForLane(l), velocity: 0.9), lane: l, step: n(32))
                case 10: b.openWorkOrder(order)
                case 11: b.take([stray], at: k)
                case 12: b.use(only: b.scope == nil ? b.library.shelves[n(b.library.shelves.count)].source : nil)
                case 13: b.take([away.apps.appending(path: "Mine.app")], at: nil)
                case 14: b.toggleMute(Family(rawValue: n(5))!)
                case 15: b.toggleRecording()
                default: b.setTempo(Double(90 + n(60)))
                }
                if n(3) == 0 { try await Task.sleep(for: .milliseconds(n(60))) }
            }
            b.stop(); if b.isRecording { b.toggleRecording(); b.stop() }
            try await Task.sleep(for: .seconds(2.5))
            healthy(b, "pool \(sounds) seed \(seed)")
            let end = b.state; var steps = 0
            while b.undo.canUndo { b.performUndo(); steps += 1 }
            try await Task.sleep(for: .seconds(1)); healthy(b, "undone \(sounds) seed \(seed)")
            for _ in 0..<steps { b.performRedo() }
            #expect(b.state == end, "redo does not lead back, pool \(sounds) seed \(seed)")
            try await Task.sleep(for: .seconds(1)); healthy(b, "redone \(sounds) seed \(seed)")
        }
        b.rememberNow(); let c = mac.bench(); try await Task.sleep(for: .milliseconds(600)); await c.open()
        #expect(c.state == b.state, "restart changed the bench"); healthy(c, "restart \(sounds)")
    }

    @Test func pointingFollowsUndo() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open(); b.clearGroove()
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1180, height: 800), styleMask: [.titled], backing: .buffered, defer: true); w.isReleasedWhenClosed = false
        let v = StageNSView(bench: b); v.frame = NSRect(x: 0, y: 0, width: 1180, height: 800); w.contentView = v
        v.setFrameSize(NSSize(width: 1180, height: 800))
        let c = v.plan.hole(0, 4), at = v.convert(NSPoint(x: c.x, y: c.y), to: nil)
        func e(_ t: NSEvent.EventType) -> NSEvent { NSEvent.mouseEvent(with: t, location: at, modifierFlags: [], timestamp: 0, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)! }
        v.mouseMoved(with: e(.mouseMoved))
        #expect(b.isPointingAtRoom && b.pointed != nil, "control: empty hole")
        v.mouseDown(with: e(.leftMouseDown)); v.mouseUp(with: e(.leftMouseUp))
        #expect(!b.isPointingAtRoom && b.stage.pegs[0][4] != nil, "control: peg placed")
        v.mouseDown(with: e(.leftMouseDown)); v.mouseUp(with: e(.leftMouseUp))
        #expect(b.isPointingAtRoom && b.stage.pegs[0][4] == nil, "control: peg taken away")
        b.performUndo()
        #expect(b.stage.pegs[0][4] != nil, "control: peg is back")
        v.pointAgain()   // the window does this whenever something is undone
        #expect(!b.isPointingAtRoom, "says 'Click for a peg' over a peg that a click would take away")
        w.contentView = nil
    }
}

nonisolated(unsafe) var fakeKey: NSWindow?
extension NSApplication { @objc dynamic var pretendKeyWindow: NSWindow? { fakeKey } }

/// Mouse, keyboard, menus and VoiceOver must all mean the same thing.
@MainActor @Suite(.serialized) struct Hands {
    private func swizzle() {
        let a = class_getInstanceMethod(NSApplication.self, #selector(getter: NSApplication.keyWindow))!, b = class_getInstanceMethod(NSApplication.self, #selector(getter: NSApplication.pretendKeyWindow))!
        method_exchangeImplementations(a, b)
    }
    private func item(_ m: NSMenu, _ key: String, _ mods: NSEvent.ModifierFlags = .command) -> BlockItem? {
        for i in m.items { if let s = i.submenu, let f = item(s, key, mods) { return f }; if let b = i as? BlockItem, b.keyEquivalent == key, b.keyEquivalentModifierMask == mods { return b } }
        return nil
    }
    private func window(_ v: NSView) -> NSWindow {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1180, height: 800), styleMask: [.titled], backing: .buffered, defer: false); w.isReleasedWhenClosed = false
        w.contentView = v; return w
    }

    // Caret in the search field, New Sounds clicked with the mouse, Command-Z.
    @Test func undoWithTheCaretInTheSearchField() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open()
        let menu = MainMenu.make(bench: b, notes: {}), undo = try #require(item(menu, "z"))
        #expect(undo.validateMenuItem(undo) == false, "control: nothing to undo yet")
        let before = b.kit; b.newParts(); #expect(await until { b.kit != before && b.undo.canUndo })
        #expect(undo.validateMenuItem(undo), "control: undo offered with no field focused")
        let host = NSHostingController(rootView: BenchView(bench: b))
        let w = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 1180, height: 800), styleMask: [.titled], backing: .buffered, defer: false); w.isReleasedWhenClosed = false
        w.contentViewController = host; w.setContentSize(NSSize(width: 1180, height: 800)); w.orderBack(nil)
        swizzle(); fakeKey = w; defer { swizzle(); fakeKey = nil; w.contentViewController = nil; w.orderOut(nil) }
        #expect(NSApp.keyWindow === w)
        b.findASound()
        let real = await until(6) { w.firstResponder is NSText }
        if !real {
            let f = NSTextField(frame: NSRect(x: 0, y: 0, width: 100, height: 24)); w.contentView!.addSubview(f); w.makeFirstResponder(f)
        }
        #expect(w.firstResponder is NSText, "control: a field has the caret")
        #expect(undo.validateMenuItem(undo), "Command-Z is dead while the caret is in the empty search field; hint says: \(b.hint ?? "-")")
    }

    @Test func voiceOverPlacesAHeldSound() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open()
        let v = StageNSView(bench: b), w = window(v); defer { w.contentView = nil }
        let on = Set(b.kit.parts.compactMap { $0?.path }), p = try #require(b.library.parts.first { !on.contains($0.path) })
        b.held = p
        let well = try #require(v.accessibilityChildren()?[14] as? BenchElement)
        #expect(well.accessibilityPerformPress())
        try await Task.sleep(for: .milliseconds(300))
        #expect(b.kit.parts[14] == p, "press played the old sound; still held: \(b.held != nil)")
    }

    @Test func aHoleClickedBeforeTheBenchIsReady() async throws {
        let mac = try PretendMac(), b = mac.bench()
        let v = StageNSView(bench: b), w = window(v); defer { w.contentView = nil }
        v.setFrameSize(NSSize(width: 1180, height: 800))
        let c = v.plan.hole(0, 4), at = v.convert(NSPoint(x: c.x, y: c.y), to: nil)
        func e(_ t: NSEvent.EventType) -> NSEvent { NSEvent.mouseEvent(with: t, location: at, modifierFlags: [], timestamp: 0, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)! }
        v.mouseDown(with: e(.leftMouseDown)); v.mouseUp(with: e(.leftMouseUp))
        await b.open()
        #expect(!b.undo.canUndo, "an undo step that does nothing: \(b.undo.undoMenuItemTitle)")
    }

    @Test func aPaintedRowIsOneStep() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open(); b.clearGroove()
        let v = StageNSView(bench: b), w = window(v); defer { w.contentView = nil }
        v.setFrameSize(NSSize(width: 1180, height: 800))
        func e(_ t: NSEvent.EventType, _ s: Int) -> NSEvent { let c = v.plan.hole(1, s); return NSEvent.mouseEvent(with: t, location: v.convert(NSPoint(x: c.x, y: c.y), to: nil), modifierFlags: [], timestamp: 0, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)! }
        v.mouseDown(with: e(.leftMouseDown, 0)); for s in 1..<8 { v.mouseDragged(with: e(.leftMouseDragged, s)) }; v.mouseUp(with: e(.leftMouseUp, 7))
        let full = b.state; #expect(b.groove.lanes[1].compactMap { $0 }.count == 8)
        b.performUndo(); #expect(b.groove.isEmpty); b.performRedo(); #expect(b.state == full)
    }

    // Through the real key monitor.
    @Test func theGridByKeyboard() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open(); b.clearGroove()
        let v = StageNSView(bench: b), w = window(v); defer { w.contentView = nil }
        w.makeFirstResponder(v); try await Task.sleep(for: .milliseconds(100))
        func press(_ code: UInt16, _ mods: NSEvent.ModifierFlags = []) { NSApp.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: mods, timestamp: 0, windowNumber: w.windowNumber, context: nil, characters: "a", charactersIgnoringModifiers: "a", isARepeat: false, keyCode: code)!) }
        press(48); try #require(b.stage.cursor != nil, "events do not reach the monitor")
        press(18); press(19)   // 1 and 2: tones
        #expect(b.groove[.tones, 0]?.key == 0); #expect(b.groove[.tones, 1]?.key == 1); #expect(b.stage.cursor! == (0, 2))
        press(123); press(51); #expect(b.groove[.tones, 1] == nil, "delete")
        press(125); press(36); #expect(b.groove[.ticks, 1] != nil, "return places a peg"); press(36); #expect(b.groove[.ticks, 1] == nil)
        press(126); press(126); #expect(b.stage.cursor!.lane == 4)
        press(48, .shift); let n = b.groove; press(18); #expect(b.groove == n, "back on the bench")
        let t = b.groove.tempo; press(126); #expect(b.groove.tempo == t + 1)
        // Grid focused, then a sound is picked and the keyboard comes back to the stage.
        press(48); b.held = b.library.parts[3]; press(20)
        #expect(b.held == nil && b.kit.parts[2] == b.library.parts[3], "a held sound goes to the key, not into the grid")
    }

    @Test func redoAfterATempoChangeMerged() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open()
        b.setTempo(100); try await Task.sleep(for: .seconds(1.2)); b.setTempo(120); b.performUndo(); #expect(b.groove.tempo == 100)
        b.setTempo(101)
        #expect(!b.undo.canRedo, "a new change leaves an old redo"); b.performUndo(); #expect(b.groove.tempo == 100, "one undo goes to \(b.groove.tempo)")
    }

    @Test func commandsUnderASheet() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open()
        let menu = MainMenu.make(bench: b, notes: {})
        let w = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 900, height: 600), styleMask: [.titled], backing: .buffered, defer: false), s = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200), styleMask: [.titled], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false; s.isReleasedWhenClosed = false; w.orderBack(nil); w.beginSheet(s) { _ in }
        #expect(w.attachedSheet === s)
        let on = menu.items.compactMap(\.submenu).flatMap(\.items).compactMap { $0 as? BlockItem }.filter { !$0.keyEquivalent.isEmpty && $0.validateMenuItem($0) }.map(\.title)
        #expect(on == ["Service Notes"])   // help may be read at any time
        w.endSheet(s); w.orderOut(nil)
    }

    @Test func aSoundThatIsGoneWakesNothing() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open()
        try #require(await until(40) { !b.audio.isRunning }, "control: the engine sleeps when nothing plays")
        let p = b.library.parts[0]; try FileManager.default.removeItem(atPath: p.path)
        b.held = p; b.audition(p)
        #expect(await until(5) { b.notice?.isProblem == true })
        #expect(!b.audio.isRunning)
    }
}

/// Whole stretches of ordinary use, from the menu to the last undo.
extension Hands { @MainActor @Suite(.serialized) struct Evenings {   // inside, so that only one of them at a time pretends to be the key window
    private func pegs(_ b: Bench) -> Int { b.groove.lanes.joined().compactMap { $0 }.count }
    private func settled(_ b: Bench) async -> Bool {
        await until(60) { (0..<keyCount).allSatisfy { b.kit.parts[$0] != nil && b.sound($0) != nil && b.stage.parts[$0].landsAt.isFinite && b.stage.parts[$0].looseAt == nil } }
    }
    private func same(_ b: Bench, _ s: Bench.State, _ what: String) {
        #expect(b.state == s, "\(what)")
        for f in Family.allCases { for i in 0..<Groove.steps where b.stage.pegs[f.rawValue][i] != b.groove[f, i] { Issue.record("\(what): peg differs") } }
        #expect((0..<keyCount).allSatisfy { b.stage.parts[$0].kept == b.kit.kept.contains($0) }, "\(what): clamps")
    }
    private func window(_ v: NSView) -> NSWindow {
        let w = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 1180, height: 800), styleMask: [.titled], backing: .buffered, defer: false); w.isReleasedWhenClosed = false
        w.contentView = v; return w
    }

    /// Right-click a disc, "Play the Whole Sound", as the menu itself does it.
    @Test func playTheWholeSoundFromTheMenu() async throws {
        let mac = try PretendMac(), a = mac.bench(); await a.open(); a.rememberNow(); try await Task.sleep(for: .seconds(2))
        // The second launch rings nothing, so the engine is off until something is played.
        let b = mac.bench(); await b.open(); #expect(await settled(b))
        let v = StageNSView(bench: b), w = window(v); defer { w.contentView = nil }
        v.setFrameSize(NSSize(width: 1180, height: 800))
        try #require(!b.audio.isRunning, "control: silent after a relaunch")
        let c = v.plan.well(14), at = v.convert(NSPoint(x: c.x, y: c.y), to: nil)
        let e = NSEvent.mouseEvent(with: .rightMouseDown, location: at, modifierFlags: [], timestamp: 0, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        let m = try #require(v.menu(for: e))
        let whole = try #require(m.items.first { $0.title == "Play the Whole Sound" }), play = try #require(m.items.first { $0.title == "Play" })
        _ = whole.target?.perform(whole.action, with: whole)
        #expect(await until(15) { b.audio.isRunning }, "whole sound: engine never woke, nothing was played; notice \(b.notice?.text ?? "none")")
        // Control: the very same call with the sound held does play.
        let p = try #require(b.kit.parts[14]); b.held = p; b.audition(p)
        #expect(await until(15) { b.audio.isRunning }, "control: audition of a held sound wakes the engine")
        b.held = nil
        _ = play.target?.perform(play.action, with: play); #expect(b.shown == 14, "control: Play works")
    }

    @Test func anEveningAtTheBench() async throws {
        let mac = try PretendMac(sounds: 60), b = mac.bench(); await b.open(); #expect(await settled(b))
        var states = [b.state]
        func did(_ what: String) { #expect(b.state != states.last, "\(what) changed nothing"); states.append(b.state) }
        b.strike(0); b.strike(11); b.start()
        b.toggleKept(3); did("keep")
        await another(b, 12); did("swap")
        for i in 0..<3 { let k = b.kit; b.newParts(); #expect(await until(60) { b.kit != k }); did("new \(i)"); #expect(b.kit.parts[3] == states[0].kit.parts[3]) }
        b.newGroove(); did("groove")
        b.setTempo(b.groove.tempo == 100 ? 101 : 100); did("tempo")
        b.toggleMute(.bass); did("mute")
        let on = Set(b.kit.parts.compactMap { $0?.path }), p = b.library.parts.first { !on.contains($0.path) }!
        b.held = p; b.audition(p); b.press(25); did("place"); #expect(b.kit.kept.contains(25))
        b.use(only: b.library.shelves.first { $0.source.name == "Beta" }!.source); #expect(await until(60) { b.scope != nil }); did("only")
        #expect((0..<keyCount).allSatisfy { b.kit.kept.contains($0) || b.kit.parts[$0]?.source.name == "Beta" })
        b.use(only: nil); #expect(await until(60) { b.scope == nil }); did("everything")
        b.stop(); #expect(await settled(b))
        for round in 0..<2 {
            for i in stride(from: states.count - 2, through: 0, by: -1) { b.performUndo(); same(b, states[i], "undo to \(i), round \(round)") }
            #expect(!b.undo.canUndo, "something is left: \(b.undo.undoMenuItemTitle)")
            for i in 1..<states.count { b.performRedo(); same(b, states[i], "redo to \(i), round \(round)") }
            #expect(!b.undo.canRedo)
        }
        #expect(await settled(b))
        b.rememberNow(); try await Task.sleep(for: .seconds(2))
        let c = mac.bench(); await c.open(); #expect(await settled(c))
        same(c, b.state, "relaunch")
        for k in 0..<keyCount { #expect(c.sound(k)?.ratio == b.sound(k)?.ratio, "key \(k) has another pitch after relaunch") }
        #expect(c.practice == b.practice)
    }

    @Test func twoPassesOverEachOther() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open(); #expect(await settled(b)); b.clearGroove(); b.setTempo(180)
        let blank = b.groove
        b.toggleRecording(); try #require(b.isRunning, "no output")
        for k in [0, 11, 22] { b.strike(k); #expect(await until(20) { b.groove.lanes[Family.of(key: k).rawValue].contains { $0?.key == k } }) }
        b.toggleRecording(); #expect(b.isRunning); #expect(b.hint?.contains("Command-Z") == true)
        let one = b.groove; #expect(pegs(b) == 3)
        try await Task.sleep(for: .seconds(3)); #expect(b.groove == one, "wrote while not recording")
        b.strike(4); try await Task.sleep(for: .seconds(1)); #expect(b.groove == one, "wrote while not recording")
        b.toggleRecording()
        for k in [31, 36] { b.strike(k); #expect(await until(20) { b.groove.lanes[Family.of(key: k).rawValue].contains { $0?.key == k } }) }
        b.toggleRunning(); #expect(!b.isRecording && !b.isRunning)
        let two = b.groove; #expect(pegs(b) == 5, "\(pegs(b))")
        b.performUndo(); #expect(b.groove == one); b.performUndo(); #expect(b.groove == blank)
        b.performRedo(); #expect(b.groove == one); b.performRedo(); #expect(b.groove == two)
    }

    @Test func theCatalogueInTheWindow() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open(); #expect(await settled(b))
        let host = NSHostingController(rootView: BenchView(bench: b))
        let w = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 1180, height: 800), styleMask: [.titled], backing: .buffered, defer: false); w.isReleasedWhenClosed = false
        w.contentViewController = host; w.setContentSize(NSSize(width: 1180, height: 800)); w.orderBack(nil)
        defer { w.contentViewController = nil; w.orderOut(nil) }
        func find<T: NSView>(_ v: NSView, _ t: T.Type) -> [T] { ((v as? T).map { [$0] } ?? []) + v.subviews.flatMap { find($0, t) } }
        func press(_ code: UInt16, _ s: String) { NSApp.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: w.windowNumber, context: nil, characters: s, charactersIgnoringModifiers: s, isARepeat: false, keyCode: code)!) }
        b.findASound()
        try #require(await until(30) { w.firstResponder is NSText }, "no caret in the search field")
        #expect(await until(10) { b.isTyping })
        let kit = b.kit
        (w.firstResponder as! NSText).insertText("beta")
        #expect(await until(20) { find(w.contentView!, NSTableView.self).contains { $0.numberOfRows >= 25 } }, "no results")
        press(18, "1"); #expect(b.held == nil); #expect(b.kit == kit)
        (w.firstResponder as? NSText)?.deleteBackward(nil)
        try await Task.sleep(for: .seconds(1))
        let table = try #require(find(w.contentView!, NSTableView.self).first { $0.numberOfRows >= 25 })
        w.makeFirstResponder(table)
        for r in [2, 5, 9, 4] { table.selectRowIndexes([r], byExtendingSelection: false); try await Task.sleep(for: .milliseconds(30)) }
        try #require(await until(20) { b.held != nil }, "picking in the list holds nothing")
        try await Task.sleep(for: .seconds(1))
        let part = try #require(b.held); #expect(!b.isTyping)
        press(14, "e")   // the third key of the second row
        #expect(b.held == nil); #expect(b.kit.parts[12] == part || b.kit.parts.contains(part), "not placed")
        #expect(await until(20) { table.selectedRow == -1 }, "the row stays picked")
        b.isCatalogueOpen = false
        #expect(await until(20) { w.firstResponder is StageNSView }, "keyboard not handed back: \(String(describing: w.firstResponder))"); #expect(!b.isTyping)
        b.performUndo(); #expect(b.kit == kit)
    }

    @Test func aWorkOrderBringsEverythingBack() async throws {
        let mac = try PretendMac(sounds: 60), b = mac.bench(); await b.open(); #expect(await settled(b))
        b.toggleKept(3); b.toggleKept(20); b.toggleMute(.ticks); b.setTempo(133); b.setSwing(0.35)
        let file = mac.root.appending(path: "mine.workorder"), was = b.state; b.save(to: file)
        b.toggleKept(3); let k = b.kit; b.newParts(); #expect(await until(60) { b.kit.parts != k.parts }); b.newGroove(); b.toggleMute(.bass)
        b.use(only: b.library.shelves[0].source); #expect(await until(60) { b.scope != nil })
        b.openWorkOrder(file); #expect(await until(30) { b.groove == was.groove })
        #expect(b.kit.parts == was.kit.parts); #expect(b.scope == nil)
        #expect(b.kit.kept == was.kit.kept, "kept keys after reopening: \(b.kit.kept.sorted()), were \(was.kit.kept.sorted())")
        #expect(await settled(b))
    }

    private func swizzle() {
        let a = class_getInstanceMethod(NSApplication.self, #selector(getter: NSApplication.keyWindow))!, b = class_getInstanceMethod(NSApplication.self, #selector(getter: NSApplication.pretendKeyWindow))!
        method_exchangeImplementations(a, b)
    }
    private func find<T: NSView>(_ v: NSView, _ t: T.Type) -> [T] { ((v as? T).map { [$0] } ?? []) + v.subviews.flatMap { find($0, t) } }
    private func show(_ b: Bench) -> NSWindow {
        let w = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 1180, height: 800), styleMask: [.titled], backing: .buffered, defer: false); w.isReleasedWhenClosed = false
        w.contentViewController = NSHostingController(rootView: BenchView(bench: b)); w.setContentSize(NSSize(width: 1180, height: 800)); w.orderBack(nil); return w
    }

    /// Search, clear the field, New Sounds with the mouse, Command-Z.
    @Test(arguments: ["typed", "escape", "backspace", "wordsLeft"]) func undoAfterASearch(how: String) async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open()
        let menu = MainMenu.make(bench: b, notes: {}), w = show(b)
        let undo = try #require(menu.items.compactMap(\.submenu).flatMap(\.items).compactMap { $0 as? BlockItem }.first { $0.keyEquivalent == "z" })
        swizzle(); fakeKey = w; defer { swizzle(); fakeKey = nil; w.contentViewController = nil; w.orderOut(nil) }
        b.findASound(); try #require(await until(30) { w.firstResponder is NSText })
        let t = w.firstResponder as! NSTextView
        if how != "typed" { t.insertText("beta", replacementRange: NSRange(location: NSNotFound, length: 0)); try await Task.sleep(for: .milliseconds(500)); #expect(t.string == "beta") }
        if how == "escape" { t.doCommand(by: #selector(NSResponder.cancelOperation(_:))); #expect(await until(10) { t.string.isEmpty }, "escape did not clear") }
        if how == "backspace" { for _ in 0..<4 { t.deleteBackward(nil) }; #expect(t.string.isEmpty) }
        try await Task.sleep(for: .milliseconds(500))
        let kit = b.kit; b.newParts(); #expect(await until(60) { b.kit != kit && b.undo.canUndo })
        #expect(w.firstResponder is NSText); #expect(undo.validateMenuItem(undo))
        let title = undo.title; _ = undo.target?.perform(undo.action, with: undo)
        #expect(b.kit == kit, "\(how): Command-Z is \"\(title)\", field now \"\(t.string)\", sounds not brought back; hint \(b.hint ?? "-")")
    }
} }

extension Hands { @MainActor @Suite(.serialized) struct SecondWeek {   // apps come and go
    private func settled(_ b: Bench) async -> Bool {
        await until(90) { (0..<keyCount).allSatisfy { b.kit.parts[$0] != nil && b.sound($0) != nil && b.stage.parts[$0].landsAt.isFinite && b.stage.parts[$0].looseAt == nil } }
    }
    private func all(_ m: NSMenu) -> [BlockItem] { m.items.flatMap { i -> [BlockItem] in if let s = i.submenu { s.delegate?.menuNeedsUpdate?(s); return all(s) }; return (i as? BlockItem).map { [$0] } ?? [] } }
    private func item(_ m: NSMenu, _ t: String) throws -> BlockItem {
        let i = try #require(all(m).first { _ = $0.validateMenuItem($0); return $0.title == t }, "no item \(t)"); return i
    }
    private func go(_ i: BlockItem) { #expect(i.validateMenuItem(i), "\(i.title) is off"); _ = i.target?.perform(i.action, with: i) }
    private func write(_ x: [Float], _ f: URL) throws { try FileManager.default.createDirectory(at: f.deletingLastPathComponent(), withIntermediateDirectories: true); try Exporter.write(left: x, right: x, to: f) }
    private func tone(_ s: Double, _ hz: Double = 330) -> [Float] { (0..<Int(s * 48000)).map { Float(sin(2 * .pi * hz * Double($0) / 48000)) * 0.5 } }
    private func still(_ s: Double) -> [Float] { .init(repeating: 0, count: Int(s * 48000)) }

    @Test func everyMainMenuItem() async throws {
        let mac = try PretendMac(sounds: 60), b = mac.bench(); await b.open(); #expect(await settled(b))
        let m = MainMenu.make(bench: b, notes: {}); var noted = false
        let m2 = MainMenu.make(bench: b, notes: { noted = true }); go(try item(m2, "Service Notes")); #expect(noted)
        func undoes(_ title: String, named: String? = nil, _ check: (Bench.State, Bench.State) -> Bool) async throws {
            let was = b.state; go(try item(m, title))
            #expect(await until(60) { b.state != was }, "\(title) changed nothing"); #expect(await settled(b))
            let now = b.state; #expect(check(was, now), "\(title) did something else")
            let u = try #require(all(m).first { $0.keyEquivalent == "z" }), r = try #require(all(m).first { $0.keyEquivalent == "Z" })
            #expect(u.validateMenuItem(u)); if let named { #expect(u.title == "Undo \(named)") }
            go(u); #expect(b.state == was, "\(title) not undone"); go(r); #expect(b.state == now, "\(title) not redone"); #expect(await settled(b))
        }
        try await undoes("New Sounds", named: "New Sounds") { a, c in c.groove == a.groove && c.kit.parts != a.kit.parts && c.scope == a.scope }
        try await undoes("New Groove", named: "New Groove") { a, c in c.kit == a.kit && c.groove != a.groove }
        for f in Family.allCases { try await undoes(f.name, named: "Mute \(f.name)") { a, c in c.groove.isMuted(f) && c.kit == a.kit }; let i = try item(m, f.name); #expect(i.state == .on) }
        let ex = try item(m, "Export Audio…"); #expect(!ex.validateMenuItem(ex))
        for f in Family.allCases { try await undoes(f.name, named: "Unmute \(f.name)") { _, c in !c.groove.isMuted(f) } }
        if b.groove.tempo > 170 || b.groove.tempo < 70 { b.setTempo(100) }
        try await Task.sleep(for: .seconds(1.2))
        try await undoes("Faster", named: "Change Tempo") { a, c in c.groove.tempo == a.groove.tempo + 1 }
        try await undoes("Slower", named: "Change Tempo") { a, c in c.groove.tempo == a.groove.tempo - 1 }
        for s in b.library.shelves {
            let t = "\(s.source.name) (\(s.parts.count))"
            try await undoes(t, named: "Use Only \(s.source.name)") { _, c in c.scope == s.source && c.kit.parts.allSatisfy { $0?.source == s.source } }
            #expect(try item(m, t).state == .on)
        }
        try await undoes("Use Everything on This Mac", named: "Use Everything") { _, c in c.scope == nil }
        try await undoes("Clear Groove", named: "Clear Groove") { a, c in c.groove.isEmpty && c.groove.tempo == a.groove.tempo }
        b.performUndo()
        go(try item(m, "Show Catalogue")); #expect(b.isCatalogueOpen); go(try item(m, "Hide Catalogue")); #expect(!b.isCatalogueOpen)
        let n = b.searches; go(try item(m, "Find a Sound…")); #expect(b.isCatalogueOpen && b.searches == n + 1); b.isCatalogueOpen = false
        let quiet = b.state
        go(try item(m, "Start")); #expect(b.isRunning); go(try item(m, "Stop")); #expect(!b.isRunning)
        go(try item(m, "Record")); #expect(b.isRecording && b.isRunning); go(try item(m, "Stop Recording")); #expect(!b.isRecording && b.isRunning)
        go(try item(m, "Silence")); #expect(!b.isRunning); #expect(b.state == quiet)
        for style in Groove.styleNames { let was = b.state; b.newGroove(style: style); #expect(b.groove.name == style); #expect(b.groove.mutes == was.groove.mutes); b.performUndo(); #expect(b.state == was) }
        // every standard item has somebody to answer it
        for i in m.items.compactMap(\.submenu).flatMap(\.items) where !(i is BlockItem) && !i.isSeparatorItem && i.submenu == nil {
            let a = try #require(i.action); #expect(NSApplication.instancesRespond(to: a) || NSWindow.instancesRespond(to: a) || NSTextView.instancesRespond(to: a), "\(i.title)")
        }
    }

    @Test func everyDiscMenuItem() async throws {
        let mac = try PretendMac(sounds: 60), b = mac.bench(); await b.open(); #expect(await settled(b))
        let v = StageNSView(bench: b), w = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 1180, height: 800), styleMask: [.titled], backing: .buffered, defer: false); w.isReleasedWhenClosed = false
        w.contentView = v; defer { w.contentView = nil }; v.setFrameSize(NSSize(width: 1180, height: 800))
        func menu(_ c: CGPoint) -> NSMenu? { v.menu(for: NSEvent.mouseEvent(with: .rightMouseDown, location: v.convert(NSPoint(x: c.x, y: c.y), to: nil), modifierFlags: [], timestamp: 0, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!) }
        #expect(menu(v.plan.hole(1, 3)) == nil); #expect(menu(CGPoint(x: v.plan.left + 3, y: v.plan.hole(1, 0).y)) == nil)
        for k in [3, 14, 25, 32, 37] {
            func pick(_ start: String) throws { let m = try #require(menu(v.plan.well(k))); go(try #require(all(m).first { $0.title.hasPrefix(start) }, "\(start) missing")) }
            var was = b.state
            try pick("Play"); #expect(b.state == was && b.shown == k)
            try pick("Swap for"); #expect(await until(30) { b.kit.parts[k] != was.kit.parts[k] }); #expect(b.state.kit.parts[k] != was.kit.parts[k]); #expect((0..<keyCount).filter { b.kit.parts[$0] != was.kit.parts[$0] } == [k]); #expect(await settled(b))
            b.performUndo(); #expect(b.state == was); #expect(await settled(b))
            try pick("Keep When"); #expect(b.kit.kept.contains(k)); #expect(all(menu(v.plan.well(k))!).first { $0.title.hasPrefix("Keep") }?.state == .on)
            try pick("Keep When"); #expect(!b.kit.kept.contains(k)); b.performUndo(); #expect(b.kit.kept.contains(k)); b.performUndo(); #expect(b.state == was)
            was = b.state; let s = b.kit.parts[k]!.source
            try pick("Use Only"); #expect(await until(60) { b.scope == s }); #expect(await settled(b)); #expect(!all(menu(v.plan.well(k))!).contains { $0.title.hasPrefix("Use Only") })
            b.performUndo(); #expect(b.state == was); #expect(await settled(b))
        }
    }

    /// The app of a kept sound was renamed or moved between two launches. The very same file is still on this Mac.
    @Test(arguments: ["Alpha 2", "Alpha"]) func aKeptSoundWhoseAppWasRenamed(to name: String) async throws {
        let mac = try PretendMac(), a = mac.bench(); await a.open(); #expect(await settled(a))
        let k = 14, p = a.library.parts.first { $0.source.name == "Alpha" }!
        a.held = p; a.press(k); #expect(await settled(a)); a.rememberNow(); try await Task.sleep(for: .seconds(2))
        let alphas = (0..<keyCount).filter { a.kit.parts[$0]?.source.name == "Alpha" }
        if name != "Alpha" { try FileManager.default.moveItem(at: mac.apps.appending(path: "Alpha.app"), to: mac.apps.appending(path: "\(name).app")) }
        let b = mac.bench(); await b.open(); #expect(await settled(b))
        #expect(b.library.parts.contains { $0.fileName == p.fileName && $0.bytes == p.bytes }, "control: the same file is in the catalogue")
        #expect(b.kit.parts[k]?.fileName == p.fileName, "kept \(p.fileName), now \(b.kit.parts[k]?.fileName ?? "-"), kept: \(b.kit.kept.contains(k)); notice: \(b.notice?.text ?? "-")")
        #expect(b.kit.kept.contains(k)); let same = alphas.filter { b.kit.parts[$0]?.fileName == a.kit.parts[$0]?.fileName }.count
        #expect(same == alphas.count, "\(same) of \(alphas.count) of its sounds are still on their keys")
    }

    /// App of a kept sound removed, another installed, between two launches.
    @Test func oneAppGoneAnotherInstalled() async throws {
        let mac = try PretendMac(), a = mac.bench(); await a.open(); #expect(await settled(a))
        let p = a.library.parts.first { $0.source.name == "Alpha" }!, q = a.library.parts.first { $0.source.name == "Beta" }!
        a.held = p; a.press(14); a.held = q; a.press(20); #expect(await settled(a)); a.rememberNow(); try await Task.sleep(for: .seconds(2))
        try FileManager.default.removeItem(at: mac.apps.appending(path: "Alpha.app")); try mac.install("Delta", sounds: 30, seed: 40)
        let b = mac.bench(); await b.open(); #expect(await settled(b))
        #expect(!b.kit.parts.contains { $0?.source.name == "Alpha" }); #expect(b.kit.parts[20] == q && b.kit.kept == [20])
        #expect(!b.library.shelves.contains { $0.source.name == "Alpha" });  #expect(b.notice?.isProblem == true); #expect(!b.undo.canUndo)
        #expect(await until(60) { b.newcomers.count == 30 }, "the first are offered at once, the rest once they have been listened to"); let was = b.state; #expect(b.offer.count == 12); b.tryNewcomers(); #expect(b.newcomers.count == 18, "what found no place is still offered"); #expect(await settled(b))
        b.performUndo(); #expect(b.state == was); #expect(b.kit.parts[20] == q)
        b.rememberNow(); try await Task.sleep(for: .seconds(2)); let c = mac.bench(); await c.open(); #expect(await settled(c)); #expect(c.state == b.state); #expect(c.notice == nil)
    }

    /// Double-clicked in Finder while the app was closed: AppDelegate hands it over in `ready`.
    @Test(arguments: [false, true]) func anOrderOpenedAtLaunch(first: Bool) async throws {
        let mac = try PretendMac(), a = mac.bench(); await a.open(); #expect(await settled(a))
        a.toggleKept(5); a.setTempo(133); let f = mac.root.appending(path: "one.workorder"); try a.workOrder().encoded().write(to: f); let one = a.state
        a.toggleKept(5); let k = a.kit; a.newParts(); #expect(await until(60) { a.kit.parts != k.parts }); a.setTempo(99); #expect(await settled(a)); a.rememberNow(); try await Task.sleep(for: .seconds(2))
        let last = a.state; if first { try FileManager.default.removeItem(at: mac.support) }
        try mac.install("Delta", sounds: 30, seed: 40)
        let b = mac.bench(); await b.open { b.take([f], at: nil) }
        #expect(await until(60) { b.groove == one.groove }); #expect(await settled(b))
        #expect(b.kit.parts == one.kit.parts && b.kit.kept == [5]);  #expect(b.notice?.text.contains("All of its") == true)
        b.performUndo(); if !first { #expect(b.state == last) }; b.performRedo(); #expect(b.groove == one.groove)
    }

    /// Two selected in Finder and opened together: with the app running the first is opened and it says so.
    @Test(arguments: [true, false]) func twoOrders(atLaunch: Bool) async throws {
        let mac = try PretendMac(), a = mac.bench(); await a.open(); #expect(await settled(a)); a.rememberNow(); try await Task.sleep(for: .seconds(2))
        var fs: [URL] = []; for (i, t) in [71.0, 172.0].enumerated() { a.setTempo(t); let f = mac.root.appending(path: "n\(i).workorder"); try a.workOrder().encoded().write(to: f); fs.append(f) }
        let b = mac.bench()
        if atLaunch { await b.open { b.take(fs, at: nil) } } else { await b.open(); b.take(fs, at: nil) }
        try await Task.sleep(for: .seconds(3));
        #expect(b.groove.tempo == 71 && b.notice?.text.contains("Only this one") == true)
    }
} }

extension Hands { @MainActor @Suite(.serialized) struct Promises {   // what the README says
    private func settled(_ b: Bench, _ s: Double = 90) async -> Bool {
        await until(s) { (0..<keyCount).allSatisfy { b.kit.parts[$0] != nil && b.sound($0) != nil && b.stage.parts[$0].landsAt.isFinite && b.stage.parts[$0].looseAt == nil } }
    }
    private func window(_ v: NSView) -> NSWindow {
        let w = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 1180, height: 800), styleMask: [.titled], backing: .buffered, defer: false); w.isReleasedWhenClosed = false
        w.contentView = v; return w
    }
    private func tone(_ s: Double, _ hz: Double = 330) -> [Float] { (0..<Int(s * 48000)).map { Float(sin(2 * .pi * hz * Double($0) / 48000)) * 0.5 } }
    private func still(_ s: Double) -> [Float] { .init(repeating: 0, count: Int(s * 48000)) }
    private func run(_ tool: String, _ a: [String]) throws { let p = Process(); p.executableURL = URL(fileURLWithPath: tool); p.arguments = a; try p.run(); p.waitUntilExit(); try #require(p.terminationStatus == 0, "\(tool) \(a)") }

    @Test func keysFromTheReadme() async throws {
        let mac = try PretendMac(sounds: 60), b = mac.bench(); await b.open(); #expect(await settled(b))
        let v = StageNSView(bench: b), w = window(v); defer { w.contentView = nil }
        w.makeFirstResponder(v); try await Task.sleep(for: .milliseconds(100))
        func press(_ code: UInt16, _ mods: NSEvent.ModifierFlags = []) { NSApp.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: mods, timestamp: 0, windowNumber: w.windowNumber, context: nil, characters: "a", charactersIgnoringModifiers: "a", isARepeat: false, keyCode: code)!) }
        let rows: [(Family, [UInt16])] = [(.tones, [18, 19, 20, 21, 23, 22, 26, 28, 25, 29]), (.ticks, [12, 13, 14, 15, 17, 16, 32, 34, 31, 35]), (.snaps, [0, 1, 2, 3, 5, 4, 38, 40, 37, 41]), (.thuds, [6, 7, 8, 9, 11]), (.bass, [45, 46, 43, 47, 44])]
        for (f, codes) in rows { for (i, c) in codes.enumerated() { press(c); #expect(b.shown == f.keyRange.lowerBound + i, "\(f) \(i)"); #expect(b.shown.map { Family.of(key: $0) } == f) } }
        press(49); #expect(b.isRunning); press(49); #expect(!b.isRunning)
        var was = b.state; press(36); #expect(await until(60) { b.kit != was.kit }); #expect(b.groove == was.groove); #expect(await settled(b))
        b.performUndo(); #expect(b.state == was); #expect(await settled(b))
        press(36, .shift); #expect(b.groove != was.groove && b.kit == was.kit); b.performUndo(); #expect(b.state == was)
        press(12, .shift); #expect(await until(30) { b.kit != was.kit }); #expect((0..<keyCount).filter { b.kit.parts[$0] != was.kit.parts[$0] } == [10]); b.performUndo()
        press(12, .option); #expect(b.kit.kept == [10]); press(12, .option); #expect(b.kit.kept.isEmpty)
        b.setTempo(100); b.setSwing(0.5); was = b.state
        press(126, [.function, .numericPad]); #expect(b.groove.tempo == 101); press(125, [.function, .numericPad]); #expect(b.groove.tempo == 100)
        press(124, [.function, .numericPad]); #expect(abs(b.groove.swing - 0.55) < 0.001); press(123, [.function, .numericPad]); #expect(abs(b.groove.swing - 0.5) < 0.001)
        press(48); #expect(b.stage.cursor != nil)
        #expect(await settled(b))
        let m = MainMenu.make(bench: b, notes: {})
        func all(_ m: NSMenu) -> [BlockItem] { m.items.flatMap { i -> [BlockItem] in if let s = i.submenu { return all(s) }; return (i as? BlockItem).map { [$0] } ?? [] } }
        func has(_ k: String, _ mods: NSEvent.ModifierFlags = .command) -> String? { let i = all(m).first { $0.keyEquivalent == k && $0.keyEquivalentModifierMask == mods }; _ = i.map { $0.validateMenuItem($0) }; return i?.title }
        #expect(["r", "l", "f", "s", "e", "z"].allSatisfy { has($0) != nil }); #expect((1...5).map { has("\($0)", [.command, .option]) } == Family.allCases.map(\.name))
    }

    /// The user edits their own sound and drops it on the same key again.
    @Test func anEditedFileDroppedAgain() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open(); #expect(await settled(b))
        let f = mac.root.appending(path: "mine.wav")
        try Exporter.write(left: tone(0.3, 200), right: tone(0.3, 200), to: f)
        b.take([f], at: 22); #expect(await until(30) { b.kit.parts[22]?.name == "mine" && b.sound(22) != nil }); #expect(await settled(b))
        let one = b.sound(22)!.samples, bytes = b.kit.parts[22]!.bytes
        try FileManager.default.removeItem(at: f); try Exporter.write(left: tone(0.15, 1500), right: tone(0.15, 1500), to: f)
        b.take([f], at: 22); try await Task.sleep(for: .seconds(3)); #expect(await settled(b))
        #expect(b.kit.parts[22]!.bytes != bytes, "control: the new file was read")
        #expect(b.sound(22)!.samples != one, "still plays the old recording")
        b.take([f], at: 23); #expect(await until(30) { b.kit.parts[23]?.name == "mine" }); #expect(await settled(b))
        #expect(b.sound(23)!.samples.count < one.count * 3 / 4, "control: on another key the new one is heard")
    }

    /// Anything in any order, while files disappear.
    @Test(arguments: 0..<4) func whileFilesDisappear(seed: Int) async throws {
        let mac = try PretendMac(sounds: 40), a = mac.bench(); await a.open(); a.rememberNow(); try await Task.sleep(for: .seconds(1))
        try mac.install("Delta", sounds: 30, seed: 77)
        let away = try PretendMac(apps: ["Mine"], sounds: 12)
        let b = mac.bench(); await b.open(); #expect(await settled(b))
        var r = SeededRNG(UInt64(900 + seed)); func n(_ k: Int) -> Int { Int(r.next() % UInt64(k)) }
        for i in 0..<70 {
            let k = n(keyCount)
            switch n(12) {
            case 0, 1: b.newParts()
            case 2: b.swap(k)
            case 3: b.toggleKept(k)
            case 4, 5: b.performUndo()
            case 6: b.performRedo()
            case 7: b.held = b.library.parts[n(b.library.parts.count)]; b.press(k)
            case 8: b.use(only: b.scope == nil ? b.library.shelves[n(b.library.shelves.count)].source : nil)
            case 9: b.take([away.apps.appending(path: "Mine.app")], at: nil)
            case 10: b.tryNewcomers()
            default: if i % 3 == 0, let p = b.kit.parts[k] { try? FileManager.default.removeItem(atPath: p.path) }
            }
            if n(3) == 0 { try await Task.sleep(for: .milliseconds(n(80))) }
        }
        #expect(await settled(b, 40), "seed \(seed): loose \((0..<keyCount).filter { b.stage.parts[$0].looseAt != nil }), empty \((0..<keyCount).filter { b.kit.parts[$0] == nil }), silent \((0..<keyCount).filter { b.sound($0) == nil })")
        try await Task.sleep(for: .seconds(1))
        #expect((0..<keyCount).allSatisfy { b.stage.parts[$0].kept == b.kit.kept.contains($0) }); #expect((0..<keyCount).allSatisfy { b.stage.cams[$0] == b.sound($0)?.cam }, "disc of another sound")
    }

    /// Only one app is played, and that app is renamed or moved out of a drop folder between two launches.
    @Test(arguments: ["rename", "move"]) func thePlayedAppMoved(how: String) async throws {
        let mac = try PretendMac(), away = try PretendMac(apps: ["Mine"], sounds: 50), a = mac.bench(); await a.open(); #expect(await settled(a))
        if how == "move" { a.take([away.apps.appending(path: "Mine.app")], at: nil) } else { a.use(only: a.library.shelves.first { $0.source.name == "Beta" }!.source) }
        #expect(await until(60) { a.scope != nil }); #expect(await settled(a)); a.toggleKept(7); a.rememberNow(); try await Task.sleep(for: .seconds(2))
        if how == "move" { try FileManager.default.moveItem(at: away.apps.appending(path: "Mine.app"), to: mac.apps.appending(path: "Mine.app")) } else { try FileManager.default.moveItem(at: mac.apps.appending(path: "Beta.app"), to: mac.apps.appending(path: "Beta 2.app")) }
        let b = mac.bench(); var early: Bench.Notice?
        await b.open { b.newParts() }
        early = b.notice
        #expect(await settled(b)); #expect(early?.isProblem != true, "\(early?.text ?? "")")
        #expect(b.scope?.name == (how == "move" ? "Mine" : "Beta 2")); #expect(b.kit.parts[7]?.fileName == a.kit.parts[7]?.fileName)
        #expect(b.kit.parts.allSatisfy { $0?.source == b.scope }); #expect(!b.newcomers.contains { $0.source == b.scope })
        let k = b.kit; b.newParts(); #expect(await until(60) { b.kit.parts != k.parts }, "New Sounds does nothing: \(b.notice?.text ?? "-")")
    }

    /// Recordings of somebody talking, made on the spot.
    private func talk(_ dir: URL, _ lines: [String]) throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for (i, t) in lines.enumerated() { try run("/usr/bin/say", ["-o", dir.appending(path: "talk\(i).aiff").path, t]) }
    }
    private static let lines = ["Hello, how are you today", "Please hold the line, somebody will be with you", "Your timer is finished now", "Welcome back to the show, everybody",
                                "The next train leaves in five minutes", "I am sorry, I did not understand that", "Turn left at the next corner", "You have three new messages"]
    private func voices(_ b: Bench) -> Int { b.kit.parts.compactMap { $0 }.filter(b.library.talks).count }

    @Test(arguments: [30, 60]) func nobodyTalksOnTheBench(sounds: Int) async throws {
        let mac = try PretendMac(apps: ["Alpha", "Beta"], sounds: sounds)
        try talk(mac.apps.appending(path: "Talk.app/Contents/Resources"), Self.lines)
        let b = mac.bench(); await b.open(); #expect(await settled(b))
        #expect(voices(b) == 0)
        for k in stride(from: 0, to: keyCount, by: 3) { await another(b, k); #expect(b.library.verdicts[b.kit.parts[k]!.path] != nil, "nobody listened"); #expect(voices(b) == 0) }
        for _ in 0..<4 { let k = b.kit; b.newParts(); #expect(await until(60) { b.kit != k }); #expect(voices(b) == 0) }
        #expect(await until(90) { !b.library.isListening })
        #expect(b.library.parts.filter(b.library.talks).count >= 6, "control: they are known as voices")
        // A friend's order asks for sounds that are not here, and that a voice is nearest to.
        var o = b.workOrder(); let v = b.library.parts.filter(b.library.talks)
        for k in o.parts.indices { o.parts[k]!.path = "/Friend/\(k).wav"; o.parts[k]!.file = "friend\(k).wav"; o.parts[k]!.bytes = 1; o.parts[k]!.features = v[k % v.count].features }
        o.groove.tempo = 71; let f = mac.root.appending(path: "o.workorder"); try o.encoded().write(to: f)
        b.take([f], at: nil); #expect(await until(60) { b.groove.tempo == 71 }); #expect(voices(b) == 0, "a voice stood in")
        // One that was asked for by name stays.
        b.mount(v[0], on: 4); #expect(voices(b) == 1)
        b.save(to: f); b.performUndo(); b.openWorkOrder(f); #expect(await until(60) { b.kit.parts[4] == v[0] })
        // Where everybody talks, they may.
        b.use(only: v[0].source); #expect(await until(60) { b.scope == v[0].source }); #expect(b.kit.parts.allSatisfy { $0?.source == v[0].source })
        #expect(await settled(b))
        b.swap(9); #expect(b.kit.parts[9] != nil)
    }

    @Test func aNewAppThatTalks() async throws {
        let mac = try PretendMac(), a = mac.bench(); await a.open(); a.rememberNow(); try await Task.sleep(for: .seconds(1))
        try talk(mac.apps.appending(path: "Talk.app/Contents/Resources"), Array(Self.lines.prefix(4)))
        let b = mac.bench(); await b.open()
        #expect(b.library.newcomers.count == 4); #expect(b.newcomers.isEmpty, "voices were offered"); b.tryNewcomers(); #expect(voices(b) == 0)
    }

    @Test func theNextTwelveLeaveTheFirstTwelve() async throws {
        let mac = try PretendMac(), a = mac.bench(); await a.open(); a.rememberNow(); try await Task.sleep(for: .seconds(1))
        try mac.install("Delta", sounds: 24, seed: 40); let b = mac.bench(); await b.open(); #expect(await settled(b))
        func there() -> Int { Set(b.kit.parts.compactMap { $0 }.filter { $0.source.name == "Delta" }.map(\.path)).count }
        #expect(b.offer.count == 12); b.tryNewcomers(); #expect(there() == 12); b.tryNewcomers(); #expect(there() == 24); #expect(await settled(b))
    }

    /// One recording in two formats ends a hair apart. In two apps it is one sound, and both copies can be found by what they are like.
    @Test func oneRecordingInTwoFormats() async throws {
        let mac = try PretendMac(), folder = { (app: String) in mac.apps.appending(path: "\(app).app/Contents/Resources") }
        try Exporter.write(left: tone(0.524), right: tone(0.524), to: folder("Alpha").appending(path: "twin.wav"))
        try run("/usr/bin/afconvert", ["-f", "caff", "-d", "ima4", folder("Alpha").appending(path: "twin.wav").path, folder("Alpha").appending(path: "twin.caf").path])
        try Exporter.write(left: tone(0.527), right: tone(0.527), to: folder("Beta").appending(path: "twin.wav"))
        let b = mac.bench(); await b.open()
        #expect(b.library.count == 91); #expect(b.library.shelves.map { $0.parts.filter { $0.name == "twin" }.count }.sorted() == [0, 1, 1])
        #expect(await until(90) { !b.library.isListening }); #expect(b.library.shelves.flatMap(\.parts).allSatisfy { b.library.verdicts[$0.path] != nil })
    }

    /// Results that turn up while somebody reads go to the end.
    @Test func resultsStayWhereTheyAre() async throws {
        let mac = try PretendMac(sounds: 60), b = mac.bench(); await b.open()
        let words = ["synthesizer", "keyboard", "telephone", "beep", "a", "instrument"]
        var shown: [String: [String]] = [:], grew = 0
        let finders = Dictionary(uniqueKeysWithValues: words.map { ($0, Catalogue.Finder()) })
        while true {
            let done = !b.library.isListening
            for w in words {
                let now = finders[w]!.hits(w, in: b.library).map(\.path), was = shown[w] ?? []
                #expect(Array(now.prefix(was.count)) == was, "\(w) moved"); #expect(Set(now).count == now.count)
                if now.count > was.count, !was.isEmpty { grew += 1 }
                shown[w] = now
            }
            if done { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(grew > 0, "control: something turned up late")
        for w in words { #expect(Set(shown[w]!) == Set(Catalogue.Finder().hits(w, in: b.library).map(\.path)), "\(w): some are missing") }
    }

    /// A new app that ships each of its sounds twice.
    @Test func everyNewcomerIsOfferedInTheEnd() async throws {
        let mac = try PretendMac(), a = mac.bench(); await a.open(); a.rememberNow(); try await Task.sleep(for: .seconds(1))
        try mac.install("Delta", sounds: 60, seed: 77)
        let r = mac.apps.appending(path: "Delta.app/Contents/Resources"); try FileManager.default.copyItem(at: r, to: mac.apps.appending(path: "Delta.app/Contents/Extra"))
        let b = mac.bench(); await b.open(); #expect(b.library.newcomers.count == 60)
        #expect(await until(90) { b.newcomers.count == 60 }, "never offered: \(60 - b.newcomers.count)")
    }

    /// Ninety voices and fourteen sounds.
    @Test func anAppThatTalksALot() async throws {
        let mac = try PretendMac(), away = try PretendMac(apps: ["Chatty"], sounds: 14), b = mac.bench(); await b.open(); #expect(await settled(b))
        let folder = away.apps.appending(path: "Chatty.app/Contents/Resources"); try talk(folder, Self.lines)
        // Ninety names for eight recordings are ninety sounds to the app, and take no time to make.
        for i in 8..<90 { try FileManager.default.copyItem(at: folder.appending(path: "talk\(i % 8).aiff"), to: folder.appending(path: "talk\(i).aiff")) }
        b.take([away.apps.appending(path: "Chatty.app")], at: nil); #expect(await until(120) { b.scope?.name == "Chatty" })
        let most = Dictionary(grouping: b.kit.parts.compactMap { $0?.path }, by: { $0 }).values.map(\.count).max() ?? 0
        #expect(most <= 10, "\(most) keys got one sound"); #expect(voices(b) == 0)
    }

    /// Command-Z takes back what was asked for last, even while it is still on its way.
    @Test func undoWhileItIsOnItsWay() async throws {
        let mac = try PretendMac(sounds: 60), b = mac.bench(); await b.open(); #expect(await settled(b))
        b.setTempo(133); b.toggleKept(3); let was = b.state
        b.newParts(); #expect(b.state == was, "control"); b.performUndo(); try await Task.sleep(for: .seconds(2)); #expect(await settled(b)); #expect(b.state == was)
        b.newParts(); #expect(await until(30) { b.kit != was.kit }); b.performUndo(); #expect(b.state == was); #expect(await settled(b))
        for k in 10..<30 { b.swap(k); b.performUndo(); #expect(b.state == was, "swap \(k)") }
        try await Task.sleep(for: .seconds(2)); #expect(await settled(b)); #expect(b.state == was)
        b.performUndo(); #expect(b.kit.kept.isEmpty, "and after that, the change before it")
    }
} }

extension Hands { @MainActor @Suite(.serialized) struct Updates {   // apps and folders change, and minds do
    private func settled(_ b: Bench, _ s: Double = 90) async -> Bool {
        await until(s) { (0..<keyCount).allSatisfy { b.kit.parts[$0] != nil && b.sound($0) != nil && b.stage.parts[$0].landsAt.isFinite && b.stage.parts[$0].looseAt == nil } }
    }
    private func tone(_ s: Double, _ hz: Double) -> [Float] { (0..<Int(s * 48000)).map { Float(sin(2 * .pi * hz * Double($0) / 48000)) * 0.5 * Float(exp(-Double($0) / 48000 * 3)) } }
    private func write(_ s: Double, _ hz: Double, _ u: URL) throws { try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true); try? FileManager.default.removeItem(at: u); let x = tone(s, hz); try Exporter.write(left: x, right: x, to: u) }
    private func run(_ tool: String, _ a: [String]) throws { let p = Process(); p.executableURL = URL(fileURLWithPath: tool); p.arguments = a; try p.run(); p.waitUntilExit(); try #require(p.terminationStatus == 0) }
    private func all(_ m: NSMenu) -> [BlockItem] { m.items.flatMap { i -> [BlockItem] in if let s = i.submenu { s.delegate?.menuNeedsUpdate?(s); return all(s) }; return (i as? BlockItem).map { [$0] } ?? [] } }

    /// An app is updated in place: same path, a kept tone recorded anew at another pitch and length, one now a voice, some gone, some added.
    @Test(arguments: ["tone", "control"]) func anAppUpdatedInPlace(how: String) async throws {
        let mac = try PretendMac(), dir = mac.apps.appending(path: "Alpha.app/Contents/Resources")
        try write(0.5, 300, dir.appending(path: "chime.wav")); try write(0.4, 500, dir.appending(path: "greet.wav"))
        let a = mac.bench(); await a.open(); #expect(await settled(a)); #expect(await until(90) { !a.library.isListening })
        let chime = a.library.parts.first { $0.name == "chime" }!
        a.mount(chime, on: 4); #expect(await settled(a))
        let f = mac.root.appending(path: "old.workorder"); try a.workOrder().encoded().write(to: f)
        a.rememberNow(); try await Task.sleep(for: .seconds(2))
        if how == "tone" {
            try write(0.9, 415, dir.appending(path: "chime.wav"))
            try? FileManager.default.removeItem(at: dir.appending(path: "greet.wav"))
            try run("/usr/bin/say", ["-o", dir.appending(path: "greet.aiff").path, "Please hold the line, somebody will be with you"])
            try run("/usr/bin/afconvert", ["-f", "WAVE", "-d", "LEI16@48000", dir.appending(path: "greet.aiff").path, dir.appending(path: "greet.wav").path]); try FileManager.default.removeItem(at: dir.appending(path: "greet.aiff"))
            for i in 0..<8 { try? FileManager.default.removeItem(at: dir.appending(path: "alpha\(i).wav")) }
            for i in 0..<5 { try write(0.3, 700 + Double(i) * 90, dir.appending(path: "fresh\(i).wav")) }
        }
        for round in 1...2 {
            let b = mac.bench(); await b.open(); #expect(await settled(b)); #expect(await until(90) { !b.library.isListening })
            let now = b.library.parts.first { $0.name == "chime" }!, right = Machinist.machine(now, forKey: 4, copy: b.kit.copy(4))!
            #expect(abs(b.sound(4)!.ratio - right.ratio) < 0.001, "\(round): plays at \(b.sound(4)!.ratio), right \(right.ratio)")
            let g = b.library.parts.first { $0.name == "greet" }!, fresh = Hearing.listen(to: g)
            #expect(b.library.talks(g) == ((fresh?.speech ?? 0) >= 0.6), "\(round): verdict belongs to the old recording")
            #expect(!b.newcomers.contains { $0.name == "greet" && how == "tone" }, "a voice is offered")
            #expect(b.kit.parts.allSatisfy { FileManager.default.fileExists(atPath: $0!.path) })
            if round == 2 { b.openWorkOrder(f); #expect(await until(30) { b.notice != nil }); #expect(await settled(b)) }
            b.rememberNow(); try await Task.sleep(for: .seconds(2))
        }
    }

    /// A folder of one's own (or an app outside /Applications) gets more sounds and is dropped again, and after a relaunch too.
    @Test func aFolderDroppedAgain() async throws {
        let mac = try PretendMac(), d = mac.root.appending(path: "My Sounds"); try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        for i in 0..<5 { try write(0.3, 300 + Double(i) * 97, d.appending(path: "mine\(i).wav")) }
        let b = mac.bench(); await b.open(); b.take([d], at: nil); #expect(await until(60) { b.scope?.name == "My Sounds" }); #expect(await settled(b))
        for i in 5..<9 { try write(0.3, 300 + Double(i) * 97, d.appending(path: "mine\(i).wav")) }
        b.take([d], at: nil); try await Task.sleep(for: .seconds(4)); #expect(await settled(b))
        func n(_ b: Bench) -> Int { b.library.shelves.first { $0.source.name == "My Sounds" }?.parts.count ?? 0 }
        #expect(n(b) == 9, "same session")
        b.rememberNow(); try await Task.sleep(for: .seconds(2)); let c = mac.bench(); await c.open(); c.take([d], at: nil); try await Task.sleep(for: .seconds(4))
        #expect(n(c) == 9, "after a relaunch")
    }

    /// With hundreds of sounds to choose from, a new set has none of the last one, however early it is asked for.
    @Test func newSoundsAreNewFromTheStart() async throws {
        let mac = try PretendMac(apps: ["Alpha", "Beta", "Gamma", "Delta"], sounds: 200), b = mac.bench(); await b.open(); #expect(await settled(b))
        #expect(b.library.isListening, "control: not everything has been heard")
        for _ in 0..<6 {
            let was = b.kit
            b.newParts(); #expect(await until(30) { b.kit.parts != was.parts }); #expect(await settled(b))
            let again = (0..<keyCount).filter { k in was.parts.contains { $0!.path == b.kit.parts[k]!.path } }
            #expect(again.isEmpty, "came back: \(again)")
        }
    }

    /// A note recorded into a hole that already has its peg is still seen to go in.
    @Test func aRecordedNoteLeavesATrace() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open(); #expect(await settled(b))
        for i in 0..<Groove.steps { b.setPeg(Peg(key: 30, velocity: 0.9), lane: Family.thuds.rawValue, step: i) }
        b.start(); #expect(await until(10) { b.stage.playhead >= 0 }); try await Task.sleep(for: .milliseconds(300))
        let was = b.stage.pegSince[Family.thuds.rawValue]
        #expect(b.stage.pegSince[Family.thuds.rawValue] == was, "control: playing alone moves nothing")
        b.toggleRecording(); b.press(30)
        #expect(await until(5) { zip(b.stage.pegSince[Family.thuds.rawValue], was).filter { $0 != $1 }.count == 1 })
        b.toggleRecording(); b.stop()
    }

    /// Return right after a launch, then Command-Z through the menu, with nothing else to undo.
    @Test func menuUndoOfTheFirstRequest() async throws {
        let mac = try PretendMac(sounds: 60), b = mac.bench(); await b.open(); #expect(await settled(b))
        let m = MainMenu.make(bench: b, notes: {}), u = try #require(all(m).first { $0.keyEquivalent == "z" }), was = b.state
        #expect(!b.undo.canUndo, "control"); b.newParts(); #expect(b.state == was, "control: on its way")
        let on = u.validateMenuItem(u)
        if on { _ = u.target?.perform(u.action, with: u) }
        try await Task.sleep(for: .seconds(3)); #expect(await settled(b)); #expect(b.state == was, "New Sounds came anyway"); #expect(on)
    }

    /// Use Only is still on its way when Command-Z comes.
    @Test func undoWhileUseOnlyIsOnItsWay() async throws {
        let mac = try PretendMac(sounds: 60), b = mac.bench(); await b.open(); #expect(await settled(b))
        b.setTempo(133); let was = b.state
        b.use(only: b.library.shelves[1].source); #expect(b.state == was, "control"); b.performUndo()
        try await Task.sleep(for: .seconds(3)); #expect(await settled(b))
        #expect(b.groove.tempo == 133, "took back the change before"); #expect(b.scope == nil)
    }

    /// Return, Command-Z, Return while the first is still being made: one set, one step.
    @Test func returnUndoReturn() async throws {
        let mac = try PretendMac(sounds: 60), b = mac.bench(); await b.open(); #expect(await settled(b))
        b.setTempo(133); let was = b.state
        b.newParts(); b.performUndo(); b.performRedo(); b.newParts(); #expect(b.state == was, "control")
        #expect(await until(30) { b.state != was }); try await Task.sleep(for: .seconds(4)); #expect(await settled(b))
        b.performUndo(); #expect(b.state == was, "one Command-Z is not enough")
        // Swaps on their way. Those that were known already have landed, and only their own step goes.
        let w = b.state
        for k in 0..<30 { b.swap(k); if b.state != w { b.performUndo(); #expect(b.state == w) } else if b.pending != nil { b.swap(k + 1); let both = b.state == w; b.performUndo(); #expect(b.state == w, "both \(both)"); break } }
        try await Task.sleep(for: .seconds(3)); #expect(b.state == w, "a swap that was taken back came anyway")
    }

    /// Everything has been heard; an app from elsewhere is dropped and Command-Z pressed before it is in.
    @Test func dropThenUndo() async throws {
        let mac = try PretendMac(), away = try PretendMac(apps: ["Mine"], sounds: 60), b = mac.bench(); await b.open(); #expect(await settled(b)); #expect(await until(90) { !b.library.isListening })
        b.setTempo(133); let was = b.state
        b.take([away.apps.appending(path: "Mine.app")], at: nil); try await Task.sleep(for: .milliseconds(150)); let pending = b.state == was
        b.performUndo(); try await Task.sleep(for: .seconds(3)); #expect(await settled(b))
        #expect(b.state == was || !pending)
        b.take([away.apps.appending(path: "Mine.app")], at: nil); #expect(await until(60) { b.scope != nil })
    }

    @Test func returnUndoReturnWithPauses() async throws {
        let mac = try PretendMac(sounds: 60), b = mac.bench(); await b.open(); #expect(await settled(b))
        b.setTempo(133); let was = b.state
        b.newParts(); try await Task.sleep(for: .milliseconds(15)); let p1 = b.state == was
        if p1 { b.performUndo(); b.newParts() }
        var kits: [[String]] = []; let end = ContinuousClock.now + .seconds(5)
        while ContinuousClock.now < end { let k = b.kit.parts.map { $0!.path }; if kits.last != k { kits.append(k) }; try await Task.sleep(for: .milliseconds(2)) }
        #expect(await settled(b)); var steps = 0; while b.state != was, steps < 5 { b.performUndo(); steps += 1 }
        #expect(steps == 1)
    }

    /// A sound of an updated app became a voice under the same name. Does it reach the bench?
    @Test func changedIntoAVoice() async throws {
        let mac = try PretendMac(apps: ["Alpha"], sounds: 20), dir = mac.apps.appending(path: "Alpha.app/Contents/Resources")
        let a = mac.bench(); await a.open(); #expect(await until(90) { !a.library.isListening }); a.rememberNow(); try await Task.sleep(for: .seconds(2))
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/say"); p.arguments = ["-o", mac.root.appending(path: "v.aiff").path, "Please hold the line, somebody will be with you"]; try p.run(); p.waitUntilExit()
        for i in 0..<6 {
            let q = Process(); q.executableURL = URL(fileURLWithPath: "/usr/bin/afconvert"); q.arguments = ["-f", "WAVE", "-d", "LEI16@48000", mac.root.appending(path: "v.aiff").path, dir.appending(path: "alpha\(i).wav").path]
            try FileManager.default.removeItem(at: dir.appending(path: "alpha\(i).wav")); try q.run(); q.waitUntilExit()
        }
        let b = mac.bench(); await b.open(); #expect(await settled(b)); #expect(await until(90) { !b.library.isListening })
        let k = b.kit; b.newParts(); #expect(await until(30) { b.kit.parts != k.parts }); #expect(await settled(b))
        let voices = (0..<keyCount).filter { (Hearing.listen(to: b.kit.parts[$0]!)?.speech ?? 0) >= 0.6 }
        #expect(voices.isEmpty)
    }

    /// A folder that holds known apps is dropped twice. `mixed` has two loose sounds beside them.
    @Test(arguments: [false, true]) func folderOfAppsAgain(mixed: Bool) async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open(); #expect(await settled(b))
        if mixed { try write(0.3, 400, mac.apps.appending(path: "one.wav")); try write(0.4, 700, mac.apps.appending(path: "two.wav")) }
        func n() -> Int { b.library.shelves.first { $0.source.name == "Apps" }?.parts.count ?? 0 }
        b.take([mac.apps], at: nil); #expect(await until(60) { b.scope?.name == "Apps" }); #expect(await settled(b))
        let first = n(); b.say(nil, for: nil)
        b.take([mac.apps], at: nil); #expect(await until(60) { b.isStripping == nil }); try await Task.sleep(for: .seconds(3)); #expect(await settled(b))
        #expect(n() == first); #expect(b.notice == nil)
    }

    /// Only another app, and back at once to the one in use.
    @Test func changedMyMind() async throws {
        let mac = try PretendMac(sounds: 60), b = mac.bench(); await b.open(); #expect(await settled(b))
        let x = b.library.shelves[0].source, y = b.library.shelves[1].source
        b.use(only: x); #expect(await until(60) { b.scope == x }); #expect(await settled(b))
        b.setTempo(133); let was = b.state
        b.use(only: y); #expect(b.state == was, "control: on its way"); b.use(only: x)
        try await Task.sleep(for: .seconds(4)); #expect(await settled(b)); #expect(b.state == was, "control: nothing came")
        #expect(b.pending == nil, "stale request"); b.performUndo(); #expect(b.groove.tempo != 133, "Command-Z did nothing")
    }

    /// Return, then Use Only. The end of the first must not hide the second.
    @Test func returnThenUseOnly() async throws {
        let mac = try PretendMac(sounds: 60), b = mac.bench(); await b.open(); #expect(await settled(b))
        b.setTempo(133); let was = b.state, y = b.library.shelves[1].source
        b.newParts(); b.use(only: y); #expect(b.pending != nil, "control")
        var hidden = false; let end = ContinuousClock.now + .seconds(60)
        while b.scope == nil, ContinuousClock.now < end { if b.pending == nil, b.state == was { hidden = true; break }; try await Task.sleep(for: .milliseconds(1)) }
        if hidden { b.performUndo() }
        #expect(!hidden, "tempo \(b.groove.tempo)"); try await Task.sleep(for: .seconds(2)); #expect(await settled(b))
    }

    /// A folder of one's own: one file is recorded anew, and the app is launched again.
    @Test func ownFolderEdited() async throws {
        let mac = try PretendMac(), d = mac.root.appending(path: "My Sounds"); try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        for i in 0..<12 { try write(0.4, 300 + Double(i) * 37, d.appending(path: "mine\(i).wav")) }
        let a = mac.bench(); await a.open(); a.take([d], at: nil); #expect(await until(60) { a.scope?.name == "My Sounds" }); #expect(await settled(a))
        #expect(await until(90) { !a.library.isListening }); a.use(only: nil); #expect(await until(60) { a.scope == nil }); a.rememberNow(); try await Task.sleep(for: .seconds(2))
        for i in 0..<12 { try write(0.7, 900 + Double(i) * 41, d.appending(path: "mine\(i).wav")) }
        let b = mac.bench(); await b.open(); #expect(await settled(b)); #expect(await until(90) { !b.library.isListening })
        let s = b.library.shelves.first { $0.source.name == "My Sounds" }!
        let stale = s.parts.filter { p in (try? FileManager.default.attributesOfItem(atPath: p.path)[.size] as? Int) != p.bytes }
        b.use(only: s.source); #expect(await until(60) { b.scope == s.source }); #expect(await settled(b))
        var off = 0
        for k in 0..<10 { let p = b.kit.parts[k]!, now = await b.library.read(URL(fileURLWithPath: p.path))!; if let r = Machinist.machine(now, forKey: k, copy: b.kit.copy(k)), abs(r.ratio - b.sound(k)!.ratio) > 0.01 { off += 1 } }
        #expect(stale.isEmpty); #expect(off == 0)
    }

    /// A loose sound is edited between two launches, saved in an order, replaced, and the order opened.
    @Test(arguments: [false, true]) func looseSoundEdited(edit: Bool) async throws {
        let mac = try PretendMac(), f = mac.root.appending(path: "mine.wav"); try write(0.3, 300, f)
        let a = mac.bench(); await a.open(); a.take([f], at: 17); #expect(await until(30) { a.kit.parts[17]?.name == "mine" }); #expect(await settled(a)); a.rememberNow(); try await Task.sleep(for: .seconds(2))
        if edit { try write(0.6, 420, f) }
        let b = mac.bench(); await b.open(); #expect(await settled(b)); #expect(b.kit.parts[17]?.name == "mine")
        let file = mac.root.appending(path: "own.workorder")
        // A file in the home folder is saved without the way to it, and the pretend Mac is not in the home folder.
        var o = b.workOrder(); o.parts[17]!.path = "mine.wav"; try o.encoded().write(to: file)
        b.toggleKept(17); b.swap(17); #expect(await until(30) { b.kit.parts[17]?.name != "mine" }); #expect(await settled(b))
        b.openWorkOrder(file); #expect(await until(60) { b.notice?.title == "own" }); #expect(await settled(b))
        #expect(b.kit.parts[17]?.name == "mine")
    }

    /// Command-Z right after opening a work order, or dropping a sound.
    @Test func undoWhileAnOrderOpens() async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open(); #expect(await settled(b))
        let f = mac.root.appending(path: "o.workorder"); var o = b.workOrder(); o.groove.tempo = 71; try o.encoded().write(to: f)
        b.setTempo(133); b.openWorkOrder(f); b.performUndo(); try await Task.sleep(for: .seconds(3)); #expect(b.groove.tempo == 133)
        let s = mac.root.appending(path: "mine.wav"); try write(0.3, 300, s)
        b.take([s], at: 5); b.performUndo(); try await Task.sleep(for: .seconds(3)); #expect(b.groove.tempo == 133); #expect(b.kit.parts[5]?.name != "mine")
    }

    /// A few hundred things a person might do.
    @Test(arguments: 0..<2) func anyOrder(seed: Int) async throws {
        let mac = try PretendMac(sounds: 60), away = try PretendMac(apps: ["Mine"], sounds: 12), b = mac.bench(); await b.open(); #expect(await settled(b))
        b.undo.levelsOfUndo = 0
        let mute = mac.root.appending(path: "Empty"); try FileManager.default.createDirectory(at: mute, withIntermediateDirectories: true)
        let loose = mac.root.appending(path: "mine.wav"), order = mac.root.appending(path: "o.workorder"); try write(0.3, 300, loose)
        let start = b.state; b.save(to: order)
        var r = SeededRNG(UInt64(7100 + seed)); func n(_ k: Int) -> Int { Int(r.next() % UInt64(k)) }
        var log: [String] = []
        for i in 0..<300 {
            let k = n(keyCount), what = n(24)
            log.append("\(what):\(k)")
            switch what {
            case 0, 1, 2: b.press(k)
            case 3, 4, 5: b.newParts()
            case 6, 7, 8: b.performUndo()
            case 9: b.performRedo()
            case 10, 11: b.swap(k)
            case 12, 13: b.toggleKept(k)
            case 14: b.take([away.apps.appending(path: "Mine.app")], at: nil)
            case 15: b.take([loose], at: k)
            case 16: b.use(only: b.library.shelves[n(b.library.shelves.count)].source)
            case 17: b.use(only: nil)
            case 18: b.setTempo(b.groove.tempo + Double(n(9)) - 4)
            case 19: b.setPeg(n(2) == 0 ? nil : Peg(key: k, velocity: 1), lane: Family.of(key: k).rawValue, step: n(Groove.steps))
            case 20: b.save(to: order)
            case 21: b.take([order], at: nil)
            case 22: b.take([mute], at: nil)
            default: b.newGroove()
            }
            if n(3) == 0 { try await Task.sleep(for: .milliseconds(n(120))) }
            if i % 50 == 49 {
                try await Task.sleep(for: .seconds(2))
                let ok = await settled(b, 40); try await Task.sleep(for: .milliseconds(300))
                #expect(ok, "seed \(seed) at \(i): loose \((0..<keyCount).filter { b.stage.parts[$0].looseAt != nil }) silent \((0..<keyCount).filter { b.sound($0) == nil })")
                #expect(b.pending == nil, "seed \(seed) at \(i): \(b.pending ?? "") never comes: \(log.suffix(14))")
                #expect((0..<keyCount).allSatisfy { b.stage.parts[$0].kept == b.kit.kept.contains($0) && b.stage.cams[$0] == b.sound($0)?.cam }, "seed \(seed) at \(i): another disc")
            }
        }
        b.rememberNow(); try await Task.sleep(for: .seconds(2)); let c = mac.bench(); await c.open(); #expect(await settled(c))
        #expect(c.state == b.state, "seed \(seed): relaunch: keys \((0..<keyCount).filter { c.kit.parts[$0] != b.kit.parts[$0] }) kept \(c.kit.kept == b.kit.kept) groove \(c.groove == b.groove) scope \(c.scope == b.scope)")
        var steps = 0; while b.pending != nil || b.undo.canUndo, steps < 2000 { b.performUndo(); steps += 1 }
        #expect(b.state == start, "seed \(seed): keys \((0..<keyCount).filter { b.kit.parts[$0] != start.kit.parts[$0] })"); #expect(await settled(b)); #expect(b.state == start)
    }

    /// Two system bundles that go by one name. Each is dropped on the window.
    @Test func systemBundlesWithOneName() async throws {
        let base = "/System/Library/PrivateFrameworks/", roots = ["SiriUI.framework", "AssistantServices.framework"].map { base + $0 }
        let l = Library(store: nil); await l.look(roots: roots)
        let all = l.parts.count; try #require(all > 0)
        for r in roots { let s = await l.strip(URL(fileURLWithPath: r)); #expect(s != nil, "\(r): nothing inside makes a sound"); #expect(l.parts.count == all) }
    }

    /// A maker's folder in Applications with apps and loose sounds of its own, dropped.
    @Test func makersFolder() async throws {
        let mac = try PretendMac(apps: ["Alpha"], sounds: 30); let f = mac.apps.appending(path: "Maker")
        for i in 0..<2 { try write(0.3, 300 + Double(i) * 200, f.appending(path: "loose\(i).wav")) }
        for i in 0..<20 { try write(0.3, 200 + Double(i) * 53, f.appending(path: "Synth.app/Contents/Resources/syn\(i).wav")) }
        let b = mac.bench(); await b.open(); #expect(await settled(b))
        b.take([f], at: nil); #expect(await until(60) { b.scope != nil }); #expect(await settled(b))
        let n = b.library.shelves.first { $0.source == b.scope }!.parts.count; #expect(n == 22, "hears only \(n) of the 22 sounds in the folder")
    }

    /// A folder outside, holding an app that is known and loose files, dropped, relaunched and dropped again.
    @Test func mixedFolderNextWeek() async throws {
        let mac = try PretendMac(), a = mac.bench(); for i in 0..<2 { try write(0.3, 300 + Double(i) * 200, mac.apps.appending(path: "loose\(i).wav")) }
        await a.open(); #expect(await settled(a))
        a.take([mac.apps], at: nil); #expect(await until(60) { a.scope?.name == "Apps" }); #expect(await settled(a))
        let first = a.library.shelves.first { $0.source.name == "Apps" }!.parts.count; #expect(await until(90) { !a.library.isListening }); a.rememberNow(); try await Task.sleep(for: .seconds(2))
        let b = mac.bench(); await b.open(); #expect(await settled(b))
        b.use(only: nil); #expect(await until(30) { b.scope == nil }); b.take([mac.apps], at: nil); #expect(await until(60) { b.scope != nil }); #expect(await settled(b))
        let again = b.library.shelves.first { $0.source == b.scope }!.parts.count; #expect(again == first, "first \(first), now \(again)")
    }

    /// A new app is installed. After the next launch Return is pressed a few times, and then the offer is taken.
    @Test(arguments: [0, 1, 3]) func newcomersAlreadyThere(returns: Int) async throws {
        let mac = try PretendMac(sounds: 60), a = mac.bench(); await a.open(); #expect(await settled(a)); #expect(await until(120) { !a.library.isListening }); a.rememberNow(); try await Task.sleep(for: .seconds(2))
        try mac.install("Fresh", sounds: 30, seed: 77)
        let b = mac.bench(); await b.open(); #expect(await settled(b)); #expect(await until(120) { !b.library.isListening })
        for _ in 0..<returns { let was = b.kit; b.newParts(); #expect(await until(30) { b.kit.parts != was.parts && b.pending == nil }); #expect(await settled(b)) }
        func doubles() -> [String] { Dictionary(grouping: b.kit.parts.map { $0!.path }, by: { $0 }).filter { $0.value.count > 1 }.map { ($0.key as NSString).lastPathComponent } }
        let there = Set(b.kit.parts.map { $0!.path }), offer = b.offer; #expect(doubles().isEmpty, "control")
        b.tryNewcomers(); #expect(await settled(b))
        #expect(offer.allSatisfy { !there.contains($0.path) }, "offers as new what is on the bench"); #expect(doubles().isEmpty, "one sound on two keys: \(doubles())")
    }

    private func different(_ b: Bench) -> Int { Set(b.kit.parts.map { $0!.path }).count }
    private func again(_ b: Bench) async { let was = b.kit.parts; b.newParts(); _ = await until(30) { b.kit.parts != was && b.pending == nil }; _ = await settled(b) }

    /// A folder of known apps is a second way to their sounds, and still is the next day.
    @Test func makerNextDay() async throws {
        let mac = try PretendMac(apps: ["Alpha"], sounds: 30), f = mac.apps.appending(path: "Maker")
        for i in 0..<2 { try write(0.3, 300 + Double(i) * 200, f.appending(path: "loose\(i).wav")) }
        for i in 0..<20 { try write(0.3, 200 + Double(i) * 53, f.appending(path: "Synth.app/Contents/Resources/syn\(i).wav")) }
        let a = mac.bench(); await a.open(); #expect(await settled(a))
        a.take([f], at: nil); #expect(await until(60) { a.scope?.name == "Maker" }); #expect(await settled(a))
        await again(a); let before = different(a); #expect(before > 10, "control")
        #expect(await until(90) { !a.library.isListening }); a.rememberNow(); try await Task.sleep(for: .seconds(2))
        let b = mac.bench(); await b.open(); #expect(await settled(b))
       
        await again(b);
        func n(_ s: String) -> Int { b.library.shelves.first { $0.source.name == s }?.parts.count ?? 0 }
        #expect(b.scope?.name == "Maker"); #expect(n("Maker") == 22); #expect(n("Synth") == 20, "the app keeps its own shelf"); #expect(b.library.places == 3)
        #expect(Set(b.library.parts.map(\.path)).count == b.library.parts.count, "every sound once")
        for q in ["maker", "synth"] { let h = Catalogue.Finder().hits(q, in: b.library); #expect(h.count >= 20); #expect(Set(h.map(\.path)).count == h.count) }
        #expect(different(b) == before, "after a relaunch New Sounds plays \(different(b)) sounds, was \(before)")
    }

    @Test func folderOfAppsNextDay() async throws {
        let mac = try PretendMac(); let a = mac.bench(); await a.open(); #expect(await settled(a))
        a.take([mac.apps], at: nil); #expect(await until(60) { a.scope?.name == "Apps" }); #expect(await settled(a))
        #expect(await until(90) { !a.library.isListening }); a.rememberNow(); try await Task.sleep(for: .seconds(2))
        let b = mac.bench(); await b.open(); #expect(await settled(b))
        #expect(b.scope?.name == "Apps")
    }

    /// The title, the line at the pointer and the peg itself ask one after the other, and have to be told the same key.
    /// A dictionary's order depends on where it is in memory, so this asks often and keeps the memory moving.
    @Test func anEmptyHoleHasOneAnswer() async throws {
        let b = try PretendMac().bench(); await b.open(); var hold: [[Int]] = []
        for _ in 0..<12 {
            for l in 0..<5 {
                #expect(Set((0..<2000).map { i in hold.append([Int](repeating: i, count: 5 + i % 40)); return b.partForLane(l) }).count == 1)
            }
            b.newGroove()
        }
        #expect(hold.count == 120_000)
    }

    /// "mail" means Mail, however many mail sounds other apps have.
    @Test func anAppsWholeNameFindsThatAppFirst() async throws {
        let mac = try PretendMac(); try write(0.3, 440, mac.apps.appending(path: "Alpha.app/Contents/Resources/beta arrived.wav"))
        let b = mac.bench(); await b.open(); let h = Catalogue.Finder().hits("Beta", in: b.library)
        #expect(h.first?.source.name == "Beta"); #expect(h.last?.name == "beta arrived"); #expect(h.count == b.library.shelves.first { $0.source.name == "Beta" }!.parts.count + 1)
    }

    @Test func searchAfterAFolder() async throws {
        let mac = try PretendMac(); let a = mac.bench(); await a.open(); #expect(await settled(a))
        func doubles() -> (Int, Int) { let h = Catalogue.Finder().hits("alpha", in: a.library); return (h.count, Set(h.map(\.path)).count) }
        let c = doubles(); #expect(c.0 == c.1, "control")
        a.take([mac.apps], at: nil); #expect(await until(60) { a.scope?.name == "Apps" }); #expect(await settled(a))
        let d = doubles(); #expect(d.0 == d.1, "\(d.0) rows for \(d.1) sounds")
    }

    @Test func undoToAnAppAfterItsFolder() async throws {
        let mac = try PretendMac(); let a = mac.bench(); await a.open(); #expect(await settled(a))
        a.take([mac.apps.appending(path: "Alpha.app")], at: nil); #expect(await until(60) { a.scope?.name == "Alpha" }); #expect(await settled(a)); let was = a.state
        a.take([mac.apps], at: nil); #expect(await until(60) { a.scope?.name == "Apps" }); #expect(await settled(a))
        a.performUndo(); #expect(a.state == was); #expect(await settled(a)); await again(a)
        #expect(a.scope?.name == "Alpha"); #expect(a.kit.parts.allSatisfy { $0!.path.contains("Alpha.app") }); #expect(a.notice?.isProblem != true)
    }

    // Folders, one home for each sound.
    private func n(_ b: Bench, _ s: String) -> Int { b.library.shelves.first { $0.source.name == s }?.parts.count ?? 0 }
    private func drop(_ b: Bench, _ u: URL, _ name: String) async -> Bool { b.take([u], at: nil); let ok = await until(60) { b.scope?.name == name && b.pending == nil && b.isStripping == nil }; let s = await settled(b); return ok && s }
    private func quit(_ b: Bench) async throws { _ = await until(120) { !b.library.isListening }; b.rememberNow(); try await Task.sleep(for: .seconds(2)) }
    private func maker(_ f: URL, loose: Int) throws {
        for i in 0..<loose { try write(0.3, 300 + Double(i) * 200, f.appending(path: "loose\(i).wav")) }
        for (a, base) in [("Zorblat", 200.0), ("Drum", 233.0)] { for i in 0..<20 { try write(0.3, base + Double(i) * 53, f.appending(path: "\(a).app/Contents/Resources/ping\(a)\(i).wav")) } }
    }

    /// control: the apps are known already.
    @Test(arguments: ["control", "outside", "installed since"]) func searchByApp(how: String) async throws {
        let mac = try PretendMac(), away = try PretendMac(apps: []), f = (how == "outside" ? away : mac).apps.appending(path: "Maker")
        if how == "control" { try maker(f, loose: 1) }
        let b = mac.bench(); await b.open(); #expect(await settled(b)); if how != "control" { try maker(f, loose: 1) }
        #expect(await drop(b, f, "Maker")); #expect(n(b, "Maker") == 41)
        #expect(Catalogue.Finder().hits("zorblat.app", in: b.library).isEmpty)
        let plain = b.library.parts.filter { $0.path.contains("Zorblat.app") }; #expect(plain.count == 20)
        #expect(plain.allSatisfy { $0.source.name == "Zorblat" }, "\(how): its sounds say From \(plain[0].source.name)"); #expect(n(b, "Zorblat") == 20, "\(how): no shelf")
        try await quit(b); let c = mac.bench(); await c.open(); #expect(await settled(c)); #expect(n(c, "Zorblat") == 20, "\(how): nor the next day")
    }

    @Test(arguments: [0, 2]) func firstSearch(loose: Int) async throws {
        let mac = try PretendMac(sounds: 900), f = mac.apps.appending(path: "Maker"); try maker(f, loose: loose); let b = mac.bench(), t = Task { await b.open() }
        #expect(await until(30) { b.library.phase == .looking }); b.take([f], at: nil)
        #expect(await until(60) { b.scope != nil }); #expect(b.library.phase == .looking, "control"); await t.value; try await Task.sleep(for: .seconds(1)); #expect(await settled(b))
        #expect(b.scope?.name == "Maker"); #expect(n(b, "Maker") == 40 + loose)
    }

    /// Between two launches Alpha is put into a folder in Applications. control: it is only renamed.
    @Test(arguments: ["control", "tidied"]) func appPutIntoAFolder(how: String) async throws {
        let mac = try PretendMac(), a = mac.bench(), fm = FileManager.default; await a.open(); #expect(await settled(a))
        let p = a.library.parts.first { $0.path.contains("Alpha.app") }!; a.mount(p, on: 5); #expect(await settled(a)); try await quit(a)
        let to = mac.apps.appending(path: how == "control" ? "Alpha Two.app" : "Music/Alpha.app"); try fm.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true); try fm.moveItem(at: mac.apps.appending(path: "Alpha.app"), to: to)
        let b = mac.bench(); await b.open(); #expect(await settled(b))
        #expect(b.kit.kept == [5] && b.kit.parts[5]?.name == p.name, "\(how): kept \(b.kit.kept.sorted()), \(b.notice?.text ?? "-")"); #expect(b.library.newcomers.isEmpty, "\(how): \(b.library.newcomers.count) offered as new")
    }

    @Test func folderRenamed() async throws {
        let mac = try PretendMac(), f = mac.apps.appending(path: "Maker"); try maker(f, loose: 2); let a = mac.bench(); await a.open(); #expect(await settled(a)); #expect(await drop(a, f, "Maker"))
        let k = (0..<keyCount).first { a.kit.parts[$0]!.path.contains("Zorblat.app") }!; a.toggleKept(k); try await quit(a)
        try FileManager.default.moveItem(at: f, to: mac.apps.appending(path: "Maker Two")); let b = mac.bench(); await b.open(); #expect(await settled(b))
        #expect(b.kit.kept == [k], "kept \(b.kit.kept) scope \(b.scope?.name ?? "-") \(b.notice?.text ?? "-")"); #expect(b.library.newcomers.isEmpty, "\(b.library.newcomers.count) offered as new")
    }

    @Test func orderWithoutTheFolder() async throws {
        let mac = try PretendMac(), f = mac.apps.appending(path: "Maker"); try maker(f, loose: 2); let a = mac.bench(); await a.open(); #expect(await settled(a)); #expect(await drop(a, f, "Maker"))
        let o = mac.root.appending(path: "o.workorder"); try a.workOrder().encoded().write(to: o); try FileManager.default.removeItem(at: f)
        let other = try PretendMac(apps: ["Other"], sounds: 50), c = other.bench(); await c.open(); c.openWorkOrder(o); #expect(await until(30) { c.notice?.title == "o" }); #expect(await settled(c)); #expect(c.scope == nil); #expect(c.notice?.line.contains("replaced") == true)
        let was = c.kit.parts; c.newParts(); #expect(await until(30) { c.kit.parts != was }); #expect(await settled(c)); #expect(c.kit.parts.allSatisfy { $0!.path.contains("Other.app") })
    }

    /// An app dropped during the first search, and quit before it is through. The rest of the Mac is not new tomorrow.
    @Test(arguments: ["control", "quit early"]) func quitDuringTheFirstSearch(how: String) async throws {
        let mac = try PretendMac(sounds: 1500), early = mac.root.appending(path: "Early"), fm = FileManager.default
        do {
            let a = mac.bench(), t = Task { await a.open() }
            #expect(await until(30) { a.library.phase == .looking })
            a.take([mac.apps.appending(path: "Alpha.app")], at: nil); #expect(await until(90) { a.scope?.name == "Alpha" })
            a.rememberNow()
            if how == "control" { await t.value; try await quit(a) } else {
                // What is on disk at this moment is what a quit leaves behind.
                try await Task.sleep(for: .milliseconds(150)); try? fm.copyItem(at: mac.support, to: early)
                await t.value; try await Task.sleep(for: .seconds(3)); try fm.removeItem(at: mac.support); try fm.moveItem(at: early, to: mac.support)
            }
        }
        let b = mac.bench(); await b.open(); #expect(await settled(b))
        #expect(b.library.newcomers.isEmpty, "\(b.library.newcomers.count) sounds offered as newly installed")
    }

    /// Whether the headline and the line at a resting pointer name the same key.
    @Test(arguments: ["control add", "remove", "undo", "groove"]) func headlineAndPointerAgree(how: String) async throws {
        let mac = try PretendMac(), b = mac.bench(); await b.open(); b.clearGroove()
        #expect(await until(30) { (0..<keyCount).allSatisfy { b.sound($0) != nil && b.stage.parts[$0].landsAt.isFinite } })
        // As a generated groove has it: a lead tick and one guest. Nobody has played yet.
        for s in 0..<8 { b.setPeg(Peg(key: 12, velocity: 0.9), lane: 1, step: s) }
        b.setPeg(Peg(key: 17, velocity: 0.9), lane: 1, step: 14)
        let host = NSHostingController(rootView: BenchView(bench: b))
        let w = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 1180, height: 800), styleMask: [.titled], backing: .buffered, defer: false); w.isReleasedWhenClosed = false
        w.contentViewController = host; w.setContentSize(NSSize(width: 1180, height: 800)); w.orderBack(nil)
        defer { w.contentViewController = nil; w.orderOut(nil) }
        func find(_ v: NSView) -> StageNSView? { (v as? StageNSView) ?? v.subviews.lazy.compactMap(find).first }
        #expect(await until(20) { find(w.contentView!).map { $0.frame.width > 1000 } == true })
        let v = try #require(find(w.contentView!))
        try await Task.sleep(for: .seconds(1))
        func e(_ t: NSEvent.EventType, _ s: Int) -> NSEvent { let c = v.plan.hole(1, s); return NSEvent.mouseEvent(with: t, location: v.convert(NSPoint(x: c.x, y: c.y), to: nil), modifierFlags: [], timestamp: 0, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)! }
        func click(_ s: Int) { v.mouseDown(with: e(.leftMouseDown, s)); v.mouseUp(with: e(.leftMouseUp, s)) }
        let at = how == "control add" ? 20 : 14
        v.mouseMoved(with: e(.mouseMoved, at)); try await Task.sleep(for: .seconds(1))
        #expect(b.pointed == b.plate?.key, "control before: line \(b.pointed ?? -1), title \(b.plate?.key ?? -1)")
        switch how {
        case "control add": click(20)
        case "remove": click(14)
        case "undo": b.performUndo()     // takes back the guest peg under the pointer
        default: for _ in 0..<40 { b.newGroove(); try await Task.sleep(for: .milliseconds(120)); if b.pointed != b.plate?.key { break } }
        }
        try await Task.sleep(for: .seconds(1.5))
        #expect(b.pointed != nil); #expect(!b.isRunning)
        #expect(b.pointed == b.plate?.key, "\(how): the line and the lit letter say key \(b.pointed ?? -1) (room \(b.isPointingAtRoom)), the headline describes key \(b.plate?.key ?? -1)")
        if how == "remove" { let says = b.pointed; click(14); #expect(b.stage.pegs[1][14]?.key == says, "the peg it promised") }
    }

    /// Two dropped folders of one name and size keep their places in the catalogue.
    @Test func twinsKeepTheirPlace() async throws {
        let mac = try PretendMac(), one = try PretendMac(apps: ["X", "Xx"], sounds: 6), two = try PretendMac(apps: ["Y", "Yy"], sounds: 6), b = mac.bench(); await b.open()
        for m in [one, two] { b.take([m.apps], at: nil); #expect(await until(40) { b.scope?.path == m.apps.resolvingSymlinksInPath().path }) }
        var orders = Set<[String]>(), hold: [[Int]] = []
        for i in 0..<200 { hold.append([Int](repeating: i, count: 5 + i % 90)); b.library.forgetMissing(like: []); orders.insert(b.library.shelves.map(\.id)) }
        #expect(orders.count == 1, "\(orders.count) orders of the same shelves")
        #expect(hold.count == 200)
    }
} }

/// What the screen says, compared with what is true, while people use it.
extension Hands { @MainActor @Suite(.serialized) struct People {
    @MainActor final class Rig {
        let mac: PretendMac, b: Bench, w: NSWindow; var v: StageNSView!; var at: BenchLayout.Target?
        init(open: Bool = true) async throws {
            mac = try PretendMac(); b = mac.bench(); if open { await b.open() }
            w = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 1180, height: 800), styleMask: [.titled], backing: .buffered, defer: false); w.isReleasedWhenClosed = false
            w.contentViewController = NSHostingController(rootView: BenchView(bench: b)); w.setContentSize(NSSize(width: 1180, height: 800)); w.orderBack(nil)
            func find(_ v: NSView) -> StageNSView? { (v as? StageNSView) ?? v.subviews.lazy.compactMap(find).first }
            #expect(await until(20) { find(self.w.contentView!).map { $0.frame.width > 1000 } == true })
            v = try #require(find(w.contentView!)); w.makeFirstResponder(v)
            if open { #expect(await still()) }
            try await Task.sleep(for: .milliseconds(500))
        }
        func close() { b.stop(); w.contentViewController = nil; w.orderOut(nil) }
        func still() async -> Bool { let b = b; return await until(40) { b.pending == nil && (0..<keyCount).allSatisfy { b.sound($0) != nil && b.stage.parts[$0].landsAt.isFinite && b.stage.parts[$0].landsAt < b.stage.now } } }
        func key(_ code: UInt16, _ mods: NSEvent.ModifierFlags = []) { NSApp.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: mods, timestamp: 0, windowNumber: w.windowNumber, context: nil, characters: "a", charactersIgnoringModifiers: "a", isARepeat: false, keyCode: code)!) }
        func e(_ t: NSEvent.EventType, _ g: BenchLayout.Target?) -> NSEvent {
            var c = CGPoint(x: 5, y: 795)
            if case .well(let k)? = g { c = v.plan.well(k) } else if case .hole(let l, let s)? = g { c = v.plan.hole(l, s) }
            return NSEvent.mouseEvent(with: t, location: v.convert(NSPoint(x: c.x, y: c.y), to: nil), modifierFlags: [], timestamp: 0, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }
        func move(_ g: BenchLayout.Target?) { at = g; v.mouseMoved(with: e(.mouseMoved, g)) }
        func click(_ g: BenchLayout.Target) { move(g); v.mouseDown(with: e(.leftMouseDown, g)); v.mouseUp(with: e(.leftMouseUp, g)) }
        func drag(_ gs: [BenchLayout.Target]) { move(gs[0]); v.mouseDown(with: e(.leftMouseDown, gs[0])); for g in gs.dropFirst() { v.mouseDragged(with: e(.leftMouseDragged, g)); at = g }; v.mouseUp(with: e(.leftMouseUp, gs.last!)) }
        var lit: Int? { b.pointed ?? (b.notice == nil && b.held == nil ? b.shown : nil) }
        var says: String { "headline \(b.plate?.key ?? -1) byHand \(b.isShownByHand), lit \(lit ?? -1), line \(b.pointed ?? -1) room \(b.isPointingAtRoom), running \(b.isRunning), notice \(b.notice?.title ?? "-")" }
        func wait(_ s: Double = 0.7) async { _ = await still(); try? await Task.sleep(for: .seconds(s)) }
    }

    /// Space, listen or move the mouse over the grid, Space.
    @Test(arguments: ["listened", "moved", "control"]) func stopWithThePointerOnAHole(how: String) async throws {
        let r = try await Rig(), b = r.b; defer { r.close() }
        b.clearGroove(); for s in stride(from: 0, to: 32, by: 4) { b.setPeg(Peg(key: 3, velocity: 0.9), lane: 0, step: s) }
        b.setPeg(Peg(key: 14, velocity: 0.9), lane: 1, step: 2)
        r.key(0); await r.wait()   // A
        if how != "moved" { r.move(.hole(lane: 1, step: 2)); try await Task.sleep(for: .seconds(0.5)); #expect(b.pointed == 14 && b.plate?.key == 14, "control \(r.says)") }
        r.key(49); #expect(await until(5) { b.isRunning })
        if how == "listened" { #expect(await until(25) { b.shown == 3 }, "the machine names nothing: \(r.says)") }
        if how == "moved" { r.move(.hole(lane: 1, step: 2)); try await Task.sleep(for: .seconds(0.5)) }
        r.key(49); #expect(!b.isRunning); await r.wait(1.5)
        #expect(b.pointed == nil || b.pointed == b.plate?.key, "\(how): \(r.says)")
        r.move(.hole(lane: 1, step: 3)); r.move(.hole(lane: 1, step: 2)); try await Task.sleep(for: .seconds(0.3))
    }

    /// The pointer rests on a hole, and something else should have the word.
    @Test(arguments: ["strike", "swap", "keep", "new sounds", "app", "placed", "problem", "typed", "delete elsewhere", "record", "undo new sounds"]) func atRest(how: String) async throws {
        let r = try await Rig(), b = r.b; defer { r.close() }
        b.clearGroove(); b.setPeg(Peg(key: 14, velocity: 0.9), lane: 1, step: 2); b.setPeg(Peg(key: 5, velocity: 0.5), lane: 0, step: 0)
        await r.wait(0.3); r.move(.hole(lane: 1, step: 2)); try await Task.sleep(for: .seconds(0.3)); #expect(b.pointed == 14 && b.plate?.key == 14, "control \(r.says)")
        var want: Int? = 14
        switch how {
        case "strike": r.key(0); want = 20
        case "swap": r.key(0, .shift); want = 20
        case "keep": r.key(0, .option); want = 20
        case "new sounds": let k = b.kit; r.key(36); #expect(await until(30) { b.kit != k }); #expect(b.pointed == nil)
        case "app": b.take([r.mac.apps.appending(path: "Beta.app")], at: nil); #expect(await until(40) { b.scope?.name == "Beta" })
        case "placed": b.held = b.library.parts.first { p in !b.kit.parts.contains(p) }; try await Task.sleep(for: .seconds(0.3)); r.key(1); want = 21
        case "problem": let u = r.mac.root.appending(path: "no.wav"); try Data("x".utf8).write(to: u); b.take([u], at: nil); #expect(await until(10) { b.notice?.isProblem == true }); await r.wait(); #expect(b.notice?.isProblem == true, "gone")
        case "typed": r.key(48); r.key(1); #expect(b.groove[.snaps, 0]?.key == 21); want = 21
        case "delete elsewhere": r.key(48); r.key(51); #expect(b.groove[.tones, 0] == nil)
        case "record": b.toggleRecording(); try await Task.sleep(for: .seconds(0.5)); r.key(0); want = 20; try await Task.sleep(for: .seconds(0.5)); r.key(53); #expect(!b.isRunning && !b.isRecording)
        default: let k = b.kit; r.key(36); #expect(await until(30) { b.kit != k }); await r.wait(); b.performUndo(); #expect(b.kit == k)
        }
        await r.wait(1)
        #expect(b.plate?.key == want && r.lit == want || b.notice != nil, "\(how) wanted \(want ?? -1): \(r.says)")
        #expect(b.plate.map { b.kit.parts[$0.key] == $0.part } ?? true, "an old name")
    }

    /// The pointer is on the grid while the Mac is searched.
    @Test func pointerThereAtLaunch() async throws {
        let r = try await Rig(open: false), b = r.b; defer { r.close() }
        r.move(.hole(lane: 1, step: 2)); await b.open(); await r.wait(1)
        #expect(b.pointed == b.plate?.key, "\(r.says)")
    }

    /// The same peg typed again.
    @Test func typedTwice() async throws {
        let r = try await Rig(), b = r.b; defer { r.close() }
        b.clearGroove(); r.key(48); r.key(0); r.key(1); await r.wait(0.3); #expect(b.shown == 21); r.key(123); r.key(123); r.key(0); await r.wait(0.3)
        #expect(b.plate?.key == 20, "typed A over A: \(r.says)")
    }

    /// Three people, at random. After each step the screen has to be true.
    @Test(arguments: ["mouse", "keys", "running"], 0..<3) func people(who: String, seed: Int) async throws {
        let r = try await Rig(), b = r.b; defer { r.close() }
        let menu = MainMenu.make(bench: b, notes: {})
        let undo = try #require(menu.items.compactMap(\.submenu).flatMap(\.items).compactMap { $0 as? BlockItem }.first { $0.keyEquivalent == "z" })
        var g = SeededRNG(UInt64(1900 + seed)); func n(_ k: Int) -> Int { Int(g.next() % UInt64(k)) }
        var log: [String] = []
        for _ in 0..<45 {
            let was = b.state, run = b.isRunning; var name: String?, did = ""
            func hole() -> BenchLayout.Target { .hole(lane: n(5), step: n(32)) }
            switch (who, n(10)) {
            case ("mouse", 0...2): let h = hole(); did = "click \(h)"; r.click(h)
            case ("mouse", 3): let l = n(5), s = n(24); did = "drag \(l),\(s)"; r.drag((0..<6).map { .hole(lane: l, step: s + $0) })
            case ("mouse", 4): let l = n(4), s = n(32); did = "drag down \(l),\(s)"; r.drag([.hole(lane: l, step: s), .hole(lane: l + 1, step: s)])
            case ("mouse", 5): let k = n(40); did = "click well \(k)"; r.click(.well(k))
            case ("mouse", 6): did = "new groove"; r.move(nil); b.newGroove(); name = "New Groove"
            case ("mouse", 7): did = "undo in place"; b.performUndo()
            case ("mouse", _): let h = hole(); did = "move \(h)"; r.move(h)
            case ("keys", 0): did = "tab"; r.key(48)
            case ("keys", 1...3): let c = KeyMap.codes[n(40)]; did = "key \(c)"; r.key(c)
            case ("keys", 4): did = "arrow"; r.key([123, 124, 125, 126][n(4)])
            case ("keys", 5): did = "return"; r.key(36); await r.wait(0.1)
            case ("keys", 6): let k = n(40); did = "keep \(k)"; r.key(KeyMap.codes[k], .option); name = b.kit.kept.contains(k) ? "Keep Sound" : "Release Sound"
            case ("keys", 7): did = "swap"; r.key(KeyMap.codes[n(40)], .shift); await r.wait(0.1); if b.state != was { name = "Swap Sound" }
            case ("keys", 8): did = "escape"; r.key(53)
            case ("keys", _): did = "undo"; b.performUndo()
            case (_, 0): did = "space"; r.key(49)
            case (_, 1): did = "record"; b.toggleRecording()
            case (_, 2...3): did = "play"; r.key(KeyMap.codes[n(40)]); try await Task.sleep(for: .milliseconds(150))
            case (_, 4): let h = hole(); did = "click \(h)"; r.click(h)
            case (_, 5): let h = hole(); did = "move \(h)"; r.move(h)
            case (_, 6): did = "mute"; let f = Family.allCases[n(5)], on = !b.groove.isMuted(f); b.toggleMute(f); name = "\(on ? "Mute" : "Unmute") \(f.name)"
            case (_, 7): did = "escape"; r.key(53)
            case (_, 8): did = "swap"; r.key(KeyMap.codes[n(40)], .shift); await r.wait(0.1)
            default: did = "undo"; b.performUndo()
            }
            await r.wait(0.25); log.append(did)
            var wrong: [String] = []
            if let k = b.pointed, !b.isRunning, k != b.plate?.key { wrong.append("line and headline disagree") }
            if let p = b.plate, b.kit.parts[p.key] != p.part { let late = await until(5) { b.plate.map { b.kit.parts[$0.key] == $0.part } ?? true }; if !late { wrong.append("old name for good") } }
            if b.pointed != nil, case .hole(let l, let s)? = r.at {
                let peg = b.stage.pegs[l][s]
                if b.isPointingAtRoom != (peg == nil) || b.pointed != (peg?.key ?? b.partForLane(l)) { wrong.append("line is not true of \(l),\(s): peg \(peg?.key ?? -1), would be \(b.partForLane(l))") }
            }
            for l in 0..<5 { for s in 0..<Groove.steps where b.stage.pegs[l][s] != b.groove[Family(rawValue: l)!, s] { wrong.append("grid differs") } }
            for k in 0..<keyCount where b.stage.parts[k].kept != b.kit.kept.contains(k) { wrong.append("clamp \(k)") }
            let on = undo.validateMenuItem(undo)
            if on != b.undo.canUndo { wrong.append("undo menu") }
            if let name, undo.title != "Undo \(name)" { wrong.append("menu says \(undo.title), was \(name)") }
            if name != nil, !b.isRunning { let now = b.state; b.performUndo(); if b.state != was { wrong.append("undo of \(name!) is not back") }; b.performRedo(); if b.state != now { wrong.append("redo") }; await r.wait(0.1) }
            #expect(wrong.isEmpty, "after \(log.suffix(5)) (ran \(run)): \(Set(wrong).sorted()) \(r.says)")
        }
    }
} }
