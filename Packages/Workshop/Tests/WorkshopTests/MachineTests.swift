import Foundation
import Testing
@testable import Workshop

@Suite struct KitTests {
    @Test func fillsEveryKeyAndRepeatsWithTheSameSeed() {
        let pool = fakePool(400)
        let a = KitBuilder.build(from: pool, seed: 9), b = KitBuilder.build(from: pool, seed: 9), c = KitBuilder.build(from: pool, seed: 10)
        #expect(a.parts.allSatisfy { $0 != nil }); #expect(a == b); #expect(a != c)
        #expect(Set(a.parts.map { $0!.path }).count == keyCount)
        #expect(Set(a.parts.map { $0!.source }).count >= 8)
    }

    @Test(arguments: [1, 2, 5, 39])
    func worksWithAlmostNothing(n: Int) {
        #expect(KitBuilder.build(from: fakePool(n), seed: 1).parts.allSatisfy { $0 != nil })
    }

    @Test func newSoundsAreAllNew() {
        let pool = fakePool(600)
        var kit = KitBuilder.build(from: pool, seed: 1)
        for s in 2..<30 {
            let next = KitBuilder.build(from: pool, seed: UInt64(s), keeping: kit)
            #expect(!zip(next.parts, kit.parts).contains { $0?.path == $1?.path })
            kit = next
        }
    }

    @Test(arguments: [100, 200, 400]) func newSoundsAreMostlyNewInAMiddlingPool(sounds: Int) {
        let pool = fakePool(sounds)
        var kit = KitBuilder.build(from: pool, seed: 1), same = 0, kits = Set<[String?]>()
        for s in 2..<42 {
            let next = KitBuilder.build(from: pool, seed: UInt64(s), keeping: kit)
            same += zip(next.parts, kit.parts).count { $0?.path == $1?.path }
            kits.insert(next.parts.map { $0?.path }); kit = next
        }
        #expect(Double(same) / 40 < (sounds < 150 ? 4 : 1.5), "\(Double(same) / 40) of 40 keys kept their sound")
        #expect(kits.count == 40)   // not the same two sets, turn and turn about
    }

    @Test func emptyPoolGivesEmptyKit() { #expect(KitBuilder.build(from: [], seed: 1).isEmpty) }

    @Test func keepsWhatYouKeep() {
        let pool = fakePool(300)
        var a = KitBuilder.build(from: pool, seed: 1); a.kept = [0, 12, 33]
        let b = KitBuilder.build(from: pool, seed: 2, keeping: a)
        for k in [0, 12, 33] { #expect(b.parts[k] == a.parts[k]) }
        #expect(b.kept == a.kept); #expect(b.parts != a.parts)
    }

    @Test func swapGivesSomethingElse() {
        let pool = fakePool(300), kit = KitBuilder.build(from: pool, seed: 1)
        for k in 0..<keyCount {
            let p = KitBuilder.swap(k, in: kit, pool: pool, seed: UInt64(k))
            #expect(p != nil); #expect(p != kit.parts[k])
        }
        #expect(KitBuilder.swap(0, in: KitBuilder.build(from: fakePool(1), seed: 1), pool: fakePool(1), seed: 1) == nil)
    }
}

@Suite struct GrooveTests {
    @Test func everySeedIsValidAndHasABackbone() {
        for seed in 0..<400 as Range<UInt64> {
            let g = Groove.generate(seed: seed)
            #expect(g.isValid); #expect(g[.thuds, 0] != nil); #expect((0..<32).contains { g[.bass, $0] != nil })
            #expect((0..<32).contains { g[.tones, $0] != nil }); #expect((0..<32).contains { g[.snaps, $0] != nil })
            #expect(g == Groove.generate(seed: seed))
        }
    }

    @Test func quantisesToTheNearestHole() {
        var g = Groove(tempo: 120, swing: 0)      // a sixteenth lasts 125 ms
        #expect(g.step(nearest: 0.05) == 0); #expect(g.step(nearest: 0.07) == 1); #expect(g.step(nearest: 3.97) == 0)
        g.swing = 1
        #expect(abs(g.time(of: 1) - (0.125 + 0.125 / 3)) < 1e-9); #expect(g.time(of: 2) == 0.25)
    }
}

@Suite struct MixerTests {
    static let click: [Float] = [1] + .init(repeating: 0, count: 40)

    func run(_ m: Mixer, seconds: Double, block: Int = 256) -> ([Float], [Mixer.Event]) {
        var out: [Float] = [], events: [Mixer.Event] = []
        var l = [Float](repeating: 0, count: block), r = l, t = 0
        while t < Int(seconds * rate) {
            m.render(left: &l, right: &r, frames: block, time: Double(t) / rate)
            m.drain { events.append($0) }
            out += l; t += block
        }
        return (out, events)
    }

    /// A long sound tried in the catalogue ends when it is put on a key, and takes nothing else with it.
    @Test func oneKeyCanBeQuieted() {
        let m = Mixer(), long = [Float](repeating: 0.5, count: Int(rate) * 2)
        m.load(long, key: Mixer.auditionKey); m.strike(Mixer.auditionKey)
        #expect(rms(run(m, seconds: 0.2).0.suffix(2000)) > 0.1)
        m.quiet(5)
        #expect(rms(run(m, seconds: 0.2).0.suffix(2000)) > 0.1, "another key's silence ended it")
        m.quiet(Mixer.auditionKey)
        #expect(rms(run(m, seconds: 0.6).0.suffix(2000)) < 0.001)
    }

    @Test(arguments: [64, 256, 1000])
    func hitsLandOnTheExactSample(block: Int) {
        let m = Mixer(); m.load(Self.click, key: 30)
        var g = Groove(tempo: 120, swing: 0.6)
        for s in [0, 1, 6, 31] { g[.thuds, s] = Peg(key: 30, velocity: 1) }
        m.set(g); m.start()
        let (out, _) = run(m, seconds: g.length * 2, block: block)
        // The room answers later and quieter, so only the direct clicks clear this bar.
        let hits = out.indices.filter { abs(out[$0]) > 0.5 }
        let want = [0, 1].flatMap { loop in [0, 1, 6, 31].map { Double(loop) * g.length + g.time(of: $0) } }.map { $0 * rate }
        #expect(hits.count == want.count)
        for (h, w) in zip(hits, want) { #expect(abs(Double(h) - w) <= 2, "\(h) vs \(w)") }
    }

    @Test func aMutedRowIsSilentButTheHandIsNot() throws {
        let m = Mixer(); m.load(Self.click, key: 30)
        var g = Groove(tempo: 120, swing: 0)
        g[.thuds, 2] = Peg(key: 30, velocity: 1)
        let plain = try JSONEncoder().encode(g)
        #expect(!String(decoding: plain, as: UTF8.self).contains("mutes"))
        g.mute(.thuds, true); #expect(!g.isAudible); #expect(g.isValid)
        #expect(try JSONDecoder().decode(Groove.self, from: JSONEncoder().encode(g)) == g)
        m.set(g); m.start()
        #expect(run(m, seconds: g.length).0.allSatisfy { abs($0) < 0.01 })
        m.strike(30)
        #expect(run(m, seconds: 0.1).0.contains { abs($0) > 0.3 })
        g.mute(.thuds, false); m.setMutes(g.mutes)
        #expect(run(m, seconds: g.length).0.contains { abs($0) > 0.5 })
        let odd = String(decoding: plain, as: UTF8.self).replacingOccurrences(of: "\"tempo\"", with: "\"mutes\":99,\"tempo\"")
        #expect(try !JSONDecoder().decode(Groove.self, from: Data(odd.utf8)).isValid)
    }

    @Test func recordsIntoTheLoopWithoutDoubling() {
        let m = Mixer(); m.load(Self.click, key: 30)
        m.set(Groove(tempo: 120, swing: 0)); m.start()
        _ = run(m, seconds: 0.48)                 // just before step 4 at 0.5 s
        m.strike(30, record: true)
        let (out, ev) = run(m, seconds: 0.2)
        #expect(ev.contains { $0.recorded && $0.step == 4 })
        #expect(out.filter { abs($0) > 0.5 }.count == 1, "the early hit must not be repeated by the machine")
        let (again, _) = run(m, seconds: 4)
        #expect(again.filter { abs($0) > 0.5 }.count == 1, "the next pass plays it")
    }

    @Test func strikesWorkWhileStoppedAndStopStops() {
        let m = Mixer(); m.load(Self.click, key: 3)
        m.strike(3)
        #expect(run(m, seconds: 0.05).0.contains { abs($0) > 0.3 })
        var g = Groove(); g[.tones, 0] = Peg(key: 3, velocity: 1); m.set(g); m.start()
        _ = run(m, seconds: 0.5); m.stop()
        let (tail, ev) = run(m, seconds: 6)
        #expect(ev.contains { $0.kind == .stopped }); #expect(!ev.contains { $0.kind == .stepped })
        #expect(rms(tail.suffix(4800)) < 1e-5)
    }

    @Test func survivesAbuse() {
        let m = Mixer()
        let long = tone(300, seconds: 2, decay: 0.5, amp: 0.9)
        m.strike(5); m.strike(-1); m.strike(999); m.load(long, key: 999); m.load([], key: 2); m.set(nil, family: .bass, step: 99)
        var r = SeededRNG(4), peak: Float = 0
        m.set(.generate(seed: 3)); m.start()
        for i in 0..<400 {
            for _ in 0..<12 { m.strike(Int(r.next() % 40), velocity: 1, record: r.chance(0.3)) }
            if i % 3 == 0 { m.load(long, key: Int(r.next() % 41)) }
            peak = max(peak, run(m, seconds: 0.005).0.map(abs).max()!)
        }
        #expect(peak <= 1); #expect(peak > 0.5); #expect(peak.isFinite)
    }

    @Test func exportIsTheLoopPlusATail() throws {
        var g = Groove(tempo: 120, swing: 0); g[.thuds, 0] = Peg(key: 30, velocity: 1)
        let (l, r) = Mixer.export(groove: g, sounds: [30: Self.click], loops: 2)
        #expect(l.count == r.count); #expect(l.count == Int((g.length * 2 + 1.8) * rate))
        #expect(l.filter { abs($0) > 0.5 }.count == 2, "no third downbeat in the tail")
        let d = try TempDir(); defer { d.remove() }
        for name in ["a.wav", "a.m4a"] {
            let u = d.url.appending(path: name)
            try Exporter.write(left: l, right: r, to: u)
            #expect(AudioIO.mono(u.path, seconds: 60) != nil)
        }
        #expect(throws: (any Error).self) { try Exporter.write(left: l, right: r, to: URL(filePath: "/no/such/dir/a.wav")) }
    }
}

@Suite struct WorkOrderTests {
    @Test func roundTripsOnTheSameMac() throws {
        let pool = fakePool(200), kit = KitBuilder.build(from: pool, seed: 5)
        let o = WorkOrder(groove: .generate(seed: 5), kit: kit, scope: "App3")
        let back = try WorkOrder.decode(o.encoded())
        #expect(back == o)
        let r = try back.rebuild(from: pool)
        #expect(r.kit.parts == kit.parts); #expect(r.matched == 40); #expect(r.replaced == 0)
    }

    @Test func anotherMacGetsNearestRelatives() throws {
        let o = WorkOrder(groove: .generate(seed: 5), kit: KitBuilder.build(from: fakePool(200), seed: 5), scope: nil)
        let theirs = fakePool(300, seed: 77).map { p in var p = p; p.path = "/Other" + p.path; p.bytes += 99_999; return p }
        let r = try o.rebuild(from: theirs)
        #expect(r.matched == 0); #expect(r.replaced == 40); #expect(r.kit.parts.allSatisfy { $0 != nil })
        let near = zip(o.parts, r.kit.parts).map { $0!.features.distance(to: $1!.features) }.reduce(0, +) / 40
        let far = zip(o.parts, theirs.shuffled()).map { $0!.features.distance(to: $1.features) }.reduce(0, +) / 40
        #expect(near < far * 0.6, "near \(near) far \(far)")
    }

    @Test func refusesBadFiles() throws {
        #expect(throws: WorkOrder.Failure.unreadable) { try WorkOrder.decode(Data("hello".utf8)) }
        #expect(throws: WorkOrder.Failure.unreadable) { try WorkOrder.decode(Data()) }
        #expect(throws: WorkOrder.Failure.newer) { try WorkOrder.decode(Data(#"{"version":99}"#.utf8)) }
        let o = WorkOrder(groove: .generate(seed: 1), kit: Kit(), scope: nil)
        let text = String(data: try o.encoded(), encoding: .utf8)!
        for (a, b) in [("\"tempo\" : ", "\"tempo\" : 9"), ("\"key\" : 3", "\"key\" : 77"), ("\"version\" : 1", "\"version\" : 1, \"x\"")] {
            let bad = text.replacingOccurrences(of: a, with: b)
            #expect(bad != text); #expect(throws: WorkOrder.Failure.unreadable) { try WorkOrder.decode(Data(bad.utf8)) }
        }
        #expect(throws: WorkOrder.Failure.empty) { try o.rebuild(from: []) }
    }

    @Test func doesNotLeakTheHomeFolder() throws {
        var kit = Kit(); var p = fakePool(1)[0]; p.path = NSHomeDirectory() + "/Applications/X.app/a.wav"; kit.parts[0] = p
        let text = String(data: try WorkOrder(groove: Groove(), kit: kit, scope: nil).encoded(), encoding: .utf8)!
        #expect(!text.contains(NSUserName() + "\\/")); #expect(!text.contains(NSHomeDirectory()))
    }
}

@Suite struct TwinTests {
    @Test func theSameRecordingIsNotUsedTwice() {
        var pool = fakePool(120)
        pool += pool.map { p in var t = p; t.path = "/Twin" + p.path.replacingOccurrences(of: ".aif", with: "-copy.wav"); t.features.peak *= 0.5; return t }
        let kit = KitBuilder.build(from: pool, seed: 8)
        for f in Family.allCases {
            let ps = f.keyRange.compactMap { kit.parts[$0] }
            for (i, a) in ps.enumerated() { for b in ps[(i + 1)...] { #expect(!a.features.isSameSound(as: b.features)) } }
        }
    }

    /// The disc in the catalogue turns once while its sound is heard. The length is known before the file is read.
    @Test(arguments: [0.3, 4.0, 14.0]) func oneTurnIsTheWholeSound(seconds: Double) throws {
        let dir = try TempDir(); defer { dir.remove() }
        let part = try dir.part("s.wav", silence(0.1) + tone(330, seconds: seconds, decay: 0.2))
        let heard = try #require(Machinist.original(part)).seconds
        #expect(abs(Machinist.originalSeconds(part) - heard) < 0.03, "turns for \(Machinist.originalSeconds(part)) s, heard for \(heard) s")
        #expect(heard <= 10)
    }

    /// Only six seconds are read. A rest at that point is not the end.
    @Test func aRestDoesNotEndALongSound() throws {
        let dir = try TempDir(); defer { dir.remove() }
        let part = try dir.part("s.wav", tone(330, seconds: 5, decay: 0) + silence(1.5) + tone(330, seconds: 2, decay: 0))
        #expect(abs(part.seconds - 8.5) < 0.01); #expect(abs(try #require(Machinist.original(part)).seconds - 8.5) < 0.05)
    }

    @Test func aSilentEndIsNotSound() throws {
        let dir = try TempDir(); defer { dir.remove() }
        let part = try dir.part("s.wav", tone(330, seconds: 3.5, decay: 0) + silence(4))
        #expect(abs(part.seconds - 3.5) < 0.01)
        let rested = try dir.part("r.wav", tone(330, seconds: 5, decay: 0) + silence(2) + tone(330, seconds: 1, decay: 0) + silence(3))
        #expect(abs(rested.seconds - 8) < 0.01)
    }

    @Test func soundsFollowTheirApp() throws {
        let dir = try TempDir(); defer { dir.remove() }
        var part = try dir.part("Old.app/Contents/Resources/a.wav", tone(330, seconds: 0.3))
        let old = dir.url.appending(path: "Old.app").path, new = dir.url.appending(path: "New.app").path
        part.source = Source(name: "Old", path: old, isApp: true); part.bytes = try Data(contentsOf: URL(fileURLWithPath: part.path)).count
        #expect(Prospector.moved([part]) { Issue.record("nothing is missing, so nothing is looked for"); return [] }.isEmpty)
        try FileManager.default.moveItem(atPath: old, toPath: new)
        let now = try #require(Prospector.moved([part]) { [old, new] }[part.path])
        #expect(now.path == new + "/Contents/Resources/a.wav"); #expect(now.source.name == "New"); #expect(now.features == part.features)
        part.bytes += 1; #expect(Prospector.moved([part]) { [old, new] }.isEmpty, "another file with the same name is not the same sound")
    }
}
