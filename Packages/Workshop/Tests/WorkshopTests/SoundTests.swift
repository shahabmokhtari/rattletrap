import AVFoundation
import Foundation
import Testing
@testable import Workshop

@Suite struct AnalyzerTests {
    @Test(arguments: [82.4, 110, 220, 440, 987.8, 1568])
    func findsPitch(hz: Double) throws {
        let f = try #require(Analyzer.analyze(tone(hz, seconds: 0.8), rate: rate))
        #expect(abs(1200 * log2(Double(f.pitch) / hz)) < 8, "got \(f.pitch)")
        #expect(f.clarity > 0.95)
    }

    @Test func noiseHasNoPitch() throws {
        let f = try #require(Analyzer.analyze(hiss(seconds: 0.3, decay: 12), rate: rate))
        #expect(f.clarity < 0.6)
        #expect(f.noisiness > 0.3)
    }

    @Test func trimsSilenceAndFindsFirstHitOnly() throws {
        let x = silence(0.25) + tone(440, seconds: 0.3, decay: 14) + silence(0.1) + tone(660, seconds: 0.4, decay: 9) + silence(0.5)
        let f = try #require(Analyzer.analyze(x, rate: rate))
        #expect(abs(f.onset - 0.25) < 0.005)
        #expect(abs(f.hit - 0.4) < 0.03, "got \(f.hit)")
        #expect(abs(Double(f.pitch) - 440) < 4)
    }

    @Test func sortsByCharacter() throws {
        let kick = try #require(Analyzer.analyze(tone(60, seconds: 0.25, decay: 18), rate: rate))
        var bright = hiss(seconds: 0.05, decay: 80); Machinist.highpass(&bright, 7000)
        let hat = try #require(Analyzer.analyze(bright, rate: rate))
        let bell = try #require(Analyzer.analyze(tone(700, seconds: 1.2, decay: 3), rate: rate))
        func best(_ f: Features) -> Family { Family.allCases.max { f.fitness(for: $0) < f.fitness(for: $1) }! }
        #expect(best(kick) == .thuds); #expect(best(hat) == .ticks); #expect(best(bell) == .tones)
    }

    @Test func refusesNothingAndRubbish() throws {
        #expect(Analyzer.analyze([], rate: rate) == nil)
        #expect(Analyzer.analyze(silence(1), rate: rate) == nil)
        #expect(Analyzer.analyze([Float](repeating: .nan, count: 4000), rate: rate) == nil)
        let d = try TempDir(); defer { d.remove() }
        let junk = d.url.appending(path: "junk.wav")
        try Data((0..<5000).map { _ in UInt8.random(in: 0...255) }).write(to: junk)
        #expect(Analyzer.analyze(path: junk.path) == nil)
        try Data().write(to: d.url.appending(path: "empty.caf"))
        #expect(Analyzer.analyze(path: d.url.appending(path: "empty.caf").path) == nil)
        #expect(Analyzer.analyze(path: "/nowhere/at/all.aiff") == nil)
    }
}

@Suite struct MachinistTests {
    @Test func tunesEveryToneKey() throws {
        let d = try TempDir(); defer { d.remove() }
        let part = try d.part("ping.wav", tone(523, seconds: 1.4, decay: 3))
        for key in Family.tones.keyRange {
            let m = try #require(Machinist.machine(part, forKey: key))
            let f = try #require(Analyzer.analyze(m.samples, rate: rate))
            let cents = 1200 * log2(Double(f.pitch) / Machinist.note(forKey: key)!)
            let off = cents - (cents / 1200).rounded() * 1200   // octaves are allowed, sour notes are not
            #expect(abs(off) < 15, "key \(key) is \(off) cents out")
        }
    }

    @Test func makesABassNoteAndADrumFromABell() throws {
        let d = try TempDir(); defer { d.remove() }
        let part = try d.part("bell.wav", tone(880, seconds: 1, decay: 4))
        let bass = try #require(Machinist.machine(part, forKey: 35))
        #expect(abs(1200 * log2(Double(Analyzer.analyze(bass.samples, rate: rate)!.pitch) / 55)) < 20)
        let drum = try #require(Machinist.machine(part, forKey: 30))
        #expect(Analyzer.analyze(drum.samples, rate: rate)!.brightness < 450)
    }

    @Test func levelsMatchWithinAFamily() throws {
        let d = try TempDir(); defer { d.remove() }
        let quiet = try d.part("q.wav", tone(500, seconds: 1, decay: 3, amp: 0.02)), loud = try d.part("l.wav", tone(600, seconds: 1, decay: 3, amp: 0.9))
        let a = Machinist.machine(quiet, forKey: 5)!.samples, b = Machinist.machine(loud, forKey: 5)!.samples
        #expect(abs(20 * log10(rms(a[0..<4800]) / rms(b[0..<4800]))) < 1.5)
        for s in [a, b] { #expect(s.map(abs).max()! <= 0.93); #expect(abs(s.first!) < 0.01); #expect(abs(s.last!) < 0.01) }
    }

    @Test func offsetInARecordingDoesNotReachTheSpeakers() throws {
        let d = try TempDir(); defer { d.remove() }
        let p = try d.part("offset", tone(110, seconds: 0.6).map { $0 * 0.6 + 0.2 })
        for key in [2, 12, 22, 32, 37] {
            let x = try #require(Machinist.machine(p, forKey: key)).samples
            #expect(abs(x.reduce(0, +) / Float(x.count)) < 0.012, "key \(key)")
        }
    }

    @Test func copiesOfOneSoundDifferInPitchAndMarks() throws {
        let d = try TempDir(); defer { d.remove() }
        let p = try d.part("only", tone(900, seconds: 0.3, decay: 14))
        var kit = Kit(); for k in 10..<14 { kit.parts[k] = p }
        #expect((10..<14).map(kit.copy) == [0, 1, 2, 3])
        #expect(kit.copy(20) == 0)
        let m = try (10..<14).map { try #require(Machinist.machine(p, forKey: $0, copy: kit.copy($0))) }
        for (a, b) in zip(m, m.dropFirst()) { #expect(b.ratio > a.ratio * 1.1); #expect(b.cam.marks == a.cam.marks + 1) }
    }

    @Test func camShowsTheSound() throws {
        let cam = Cam.cut(from: tone(100, seconds: 0.5, decay: 12))
        #expect(cam.radius.count == Cam.steps)
        #expect(cam.radius[4] > 0.9); #expect(cam.radius[250] < 0.3)
        #expect(cam.radius.allSatisfy { (0...1).contains($0) })
        #expect(Cam.cut(from: []) == .blank)
    }

    @Test func missingFileGivesNothing() {
        #expect(Machinist.machine(fakePool(1)[0], forKey: 0) == nil)
    }
}

@Suite struct ProspectorTests {
    @Test func findsBuriedSoundsAndSkipsVoices() throws {
        let d = try TempDir(); defer { d.remove() }
        try d.wav("Foo.app/Contents/Resources/deep/er/ping.wav", tone(400, seconds: 0.1))
        try d.wav("Foo.app/Contents/TextToSpeech/hello.wav", tone(400, seconds: 0.1))
        try Data("x".utf8).write(to: d.url.appending(path: "Foo.app/Contents/notes.txt"))
        let found = Prospector.list(d.url.path)
        #expect(found.count == 1)
        #expect(found.first?.path.hasSuffix("ping.wav") == true)
        #expect(Prospector.list("/no/such/folder").isEmpty)
    }

    @Test func namesTheOutermostApp() {
        let s = Prospector.source(of: "/Applications/Big.app/Contents/Frameworks/Small.app/Contents/x.aif")
        #expect(s.name == "Big"); #expect(s.path == "/Applications/Big.app"); #expect(s.isApp)
        #expect(Prospector.source(of: "/System/Library/Sounds/Sosumi.aiff").name == "Alert Sounds")
        #expect(Prospector.source(of: "/System/Library/PrivateFrameworks/ScreenReader.framework/Versions/A/a.aiff").name == "VoiceOver")
        #expect(Prospector.source(of: "/tmp/loose/a.wav").name == "loose")
    }

    @Test func thisMacIsFullOfSounds() {
        let sounds = Prospector.list("/System/Library/Sounds")
        #expect(sounds.contains { $0.path.hasSuffix("Sosumi.aiff") })
        #expect(sounds.allSatisfy { Analyzer.analyze(path: $0.path) != nil })
    }

    /// Apple's analyser brings the app down at these rates if it is given the sound as it is.
    @Test(arguments: [UInt32(352_800), 384_000, 768_000]) func veryHighSampleRatesAreHeardSafely(_ rate: UInt32) throws {
        let dir = try TempDir(); defer { dir.remove() }
        var d = Data()
        func put<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        let n = 80_000
        d.append(Data("RIFF".utf8)); put(UInt32(36 + n * 2)); d.append(Data("WAVEfmt ".utf8)); put(UInt32(16)); put(UInt16(1)); put(UInt16(1))
        put(rate); put(rate * 2); put(UInt16(2)); put(UInt16(16)); d.append(Data("data".utf8)); put(UInt32(n * 2))
        for i in 0..<n { put(Int16(sin(Double(i) * 0.02) * 20000 * exp(-Double(i) / 30_000))) }
        let url = dir.url.appending(path: "fast.wav"); try d.write(to: url)
        let f = try #require(Analyzer.analyze(path: url.path))
        let p = Part(path: url.path, bytes: d.count, source: Prospector.source(of: url.path), features: f)
        #expect(Hearing.listen(to: p) != nil); #expect(Machinist.machine(p, forKey: 22) != nil)
    }

    /// Apple's classifier waits for three seconds unless told otherwise, and then says nothing about most of the Mac.
    @Test(arguments: ["Glass", "Tink", "Hero", "Submarine"]) func shortSoundsAreHeardToo(_ name: String) throws {
        let path = "/System/Library/Sounds/\(name).aiff", f = try #require(Analyzer.analyze(path: path)); #expect(f.duration < 3)
        let v = try #require(Hearing.listen(to: Part(path: path, bytes: 1, source: Prospector.source(of: path), features: f)))
        #expect(!v.resembles.isEmpty); #expect(v.speech < 0.6); if name == "Glass" { #expect(!Set(v.resembles).isDisjoint(with: ["bell", "glockenspiel", "mallet percussion"])) }
    }

    @Test func longSoundsSayHowLongTheyAre() throws {
        let dir = try TempDir(); defer { dir.remove() }
        let long = try dir.part("long.wav", tone(300, seconds: 9, decay: 0.1)), short = try dir.part("short.wav", tone(300, seconds: 0.5))
        #expect(abs(long.seconds - 9) < 0.01); #expect(short.seconds < 0.51)
    }

    @Test func compressedExportsAreCompressed() throws {
        let dir = try TempDir(); defer { dir.remove() }
        for ext in ["m4a", "mp4"] {
            let u = dir.url.appending(path: "x.\(ext)"), x = tone(400, seconds: 1)
            try Exporter.write(left: x, right: x, to: u)
            #expect(try AVAudioFile(forReading: u).fileFormat.settings[AVFormatIDKey] as? UInt32 == kAudioFormatMPEG4AAC)
        }
    }

    @Test(arguments: [
        ("end_call_tone_cept", "End Call Tone Europe"), ("axloadcomplete", "Load Complete"), ("Siri+ Buddy V1 A 240321_ML", "Siri+ Buddy A"),
        ("Tri-Tone", "Tri-Tone"), ("Mail Fetch Error", "Mail Fetch Error"), ("Arpeggio-EncoreInfinitum", "Arpeggio"), ("connect_power-D52-D53-D54", "Connect Power"),
        ("msosndCmdbarUndock", "Toolbar Undock"), ("ObjectOutOfView", "Object Out of View"), ("SpeechOn", "Speech On"), ("ringtone-you-would-be-glad-to-know", "Ringtone You Would Be Glad to Know"),
        ("seagulls-chatting-385", "Seagulls Chatting"), ("intro-ja-J152", "Intro Japanese"), ("intro-ro-BBBAA77A32-C4EBFEA440", "Intro Romanian"), ("SoundTrack-Superhero3", "Sound Track Superhero 3"),
        ("MU_Trans38to60", "Trans 38 to 60"), ("vc~callwaitingring", "Call Waiting Ring"), ("goodbye", "Goodbye"), ("200312_ch_FPO-D52-D53-D54", "Unnamed Sound"), ("", "Unnamed Sound"), ("音", "音"), ("A1", "A1"),
        ("Glass", "Glass"), ("TOM_low", "TOM Low"), ("DOG_bark", "DOG Bark"), ("GPSLost", "GPS Lost"), ("GKInvite", "Invite"), ("MU_Body10a", "Body 10a"), ("wl_completion_sound.13a69e47a3545eb5ac81", "Completion Sound"), ("footstep_001", "Footstep 001"), ("kick-v1", "Kick V1"), ("tone-440", "Tone 440"), ("ON_switch", "ON Switch"), ("NO_signal", "NO Signal"),
        ("USBConnect", "USB Connect"), ("intro_to", "Intro To"), ("intro_hi", "Intro Hi"), ("intro-hi", "Intro Hindi"), ("20240315_103000", "20240315_103000"), ("v4_level1_urgent_ML", "Level 1 Urgent"),
        ("KNMacLiveVideo", "Mac Live Video"), ("🎺🎺", "🎺🎺"), ("---", "---"), ("مرحبا", "مرحبا"), ("marimba.05", "Marimba 05"), ("buttonUpOff", "Button Up Off"), ("mic_open-Announce", "Mic Open"), ("Telephone Ringing 01", "Telephone Ringing 01"),
    ]) func fileNamesBecomeTitles(_ file: String, _ title: String) { #expect(Title.plain(file) == title) }
}
