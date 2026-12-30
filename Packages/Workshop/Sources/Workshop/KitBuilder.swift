import Foundation

/// Which part sits on which key.
public struct Kit: Codable, Sendable, Equatable {
    public var parts: [Part?]
    public var kept: Set<Int> = []
    /// The same sound under a new path, after its app was renamed or moved.
    public mutating func follow(_ part: Part, on key: Int) {
        if let s = settled?[key], s.path == parts[key]?.path { settled![key] = Settled(path: part.path, copy: s.copy) }
        parts[key] = part
    }

    /// Copies whose pitch is settled. It holds only for as long as the key has the same sound.
    public var settled: [Int: Settled]?
    public struct Settled: Codable, Sendable, Equatable { public var path: String; public var copy: Int }

    public init(parts: [Part?] = .init(repeating: nil, count: keyCount)) { self.parts = parts }
    public var isEmpty: Bool { parts.allSatisfy { $0 == nil } }

    /// Which copy of a sound a key holds, when several keys in one family hold the same: the lowest number still free.
    public func copy(_ key: Int) -> Int {
        guard let p = parts[key] else { return 0 }
        if let s = settled?[key], s.path == p.path { return s.copy }
        let same = Family.of(key: key).keyRange.filter { parts[$0]?.path == p.path }
        let taken = Set(same.compactMap { k in settled?[k].flatMap { $0.path == p.path ? $0.copy : nil } })
        var number = 0, before = same.filter { $0 < key && settled?[$0]?.path != p.path }.count
        while true {
            if !taken.contains(number) { if before == 0 { return number }; before -= 1 }
            number += 1
        }
    }

    /// Puts a sound on a key. Every kept key stays exactly as it sounds.
    public mutating func put(_ part: Part?, on key: Int) {
        for k in kept { settle(k) }
        settled?[key] = nil
        parts[key] = part
        if kept.contains(key) { settle(key) }
    }

    /// The part of a kit nothing may change on its own.
    public var keptParts: [Int: Part] { Dictionary(uniqueKeysWithValues: kept.compactMap { k in parts[k].map { (k, $0) } }) }

    /// From now on this key sounds as it does now, whatever happens to its neighbours.
    public mutating func settle(_ key: Int) {
        guard let p = parts[key] else { return }
        let c = copy(key)
        settled = (settled ?? [:]).merging([key: Settled(path: p.path, copy: c)]) { $1 }
    }
}

public enum KitBuilder {
    /// Whether a sound is at home in a row, and not just the best there is.
    public static func suits(_ p: Part, _ family: Family) -> Bool { p.features.fitness(for: family) > 0.55 }

    /// Fills forty keys from whatever there is, even if that is a single sound.
    public static func build(from pool: [Part], seed: UInt64, keeping old: Kit? = nil) -> Kit {
        var kit = Kit()
        guard !pool.isEmpty else { return kit }
        var rng = SeededRNG(seed)
        var used = Set<String>()
        if let old {
            kit.kept = old.kept
            for k in old.kept { if let p = old.parts[k] { kit.settled = (kit.settled ?? [:]).merging([k: .init(path: p.path, copy: old.copy(k))]) { $1 } }; kit.parts[k] = old.parts[k]; if let n = old.parts[k]?.fileName { used.insert(n) } }
        }
        // The same recording may be in another app under another name, and is no newer for that.
        let last = (old?.parts ?? []).compactMap { $0 }, names = Set(last.map(\.fileName))
        let stale = last.isEmpty ? [] : Set(pool.filter { p in names.contains(p.fileName) || last.contains { $0.features.isSameSound(as: p.features) } }.map(\.path))
        // Scarce families choose first, or the tones would eat every pitched sound the bass needs.
        for family in [Family.thuds, .bass, .snaps, .ticks, .tones] {
            var picks = choose(family, from: pool, count: family.keyRange.count, stale: stale, used: &used, rng: &rng)
            // Lay pitched parts out low to high so each moves as little as possible to reach its note.
            if family == .tones || family == .bass { picks.sort { $0.features.pitch < $1.features.pitch } }
            if family == .ticks { picks.sort { $0.features.hit < $1.features.hit } }
            if family == .thuds { picks.sort { $0.features.brightness < $1.features.brightness } }
            for (key, part) in zip(family.keyRange, picks) where !kit.kept.contains(key) { kit.parts[key] = part }
        }
        return kit
    }

    /// A different sound for one key, similar enough to keep the groove.
    public static func swap(_ key: Int, in kit: Kit, pool: [Part], seed: UInt64) -> Part? {
        guard let current = kit.parts[key] else {
            return build(from: pool, seed: seed).parts[key]
        }
        let family = Family.of(key: key)
        let present = Set(kit.parts.compactMap { $0?.path })
        var rng = SeededRNG(seed)
        let ranked = pool
            .filter { !present.contains($0.path) && $0.fileName != current.fileName && $0.features.fitness(for: family) > 0.25 }
            .map { ($0, $0.features.distance(to: current.features) * (0.6 + rng.unit())) }
            .sorted { $0.1 < $1.1 }
        if let r = ranked.prefix(12).randomElement(using: &rng) { return r.0 }
        return pool.filter { $0.path != current.path }.randomElement(using: &rng)
    }

    /// Nearest relative on this Mac of a part that only exists on another.
    public static func nearest(to f: Features, family: Family, in pool: [Part], avoiding used: Set<String>) -> Part? {
        pool.filter { !used.contains($0.path) }.min {
            $0.features.distance(to: f) - $0.features.fitness(for: family) < $1.features.distance(to: f) - $1.features.fitness(for: family)
        } ?? pool.first
    }

    private static func choose(_ family: Family, from pool: [Part], count: Int, stale: Set<String>,
                               used: inout Set<String>, rng: inout SeededRNG) -> [Part] {
        var scored = pool.map { ($0, $0.features.fitness(for: family)) }.sorted {
            $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.path < $1.0.path
        }
        // A sound that fits is worth more than variety, but among those that fit, variety wins.
        let good = scored.filter { suits($0.0, family) }
        // Asked for new sounds, nobody wants the ones they just had, as long as there are plenty of others.
        let fresh = good.filter { !stale.contains($0.0.path) }, isPlenty = fresh.count >= count * 2
        if isPlenty { scored = fresh } else if good.count >= count * 2 { scored = good } else { scored = Array(scored.prefix(max(count * 2, good.count))) }

        var bySource: [Source: [(Part, Float)]] = [:]
        for s in scored { bySource[s.0.source, default: []].append(s) }
        var out: [Part] = []
        var tries = 0
        let sources = bySource.keys.sorted { $0.path < $1.path }
        while out.count < count, tries < 400 {
            tries += 1
            // Pick the app first, then the sound, so one noisy app cannot fill the bench.
            let source = sources[Int(rng.unit() * Float(sources.count)) % sources.count]
            guard let options = bySource[source], !options.isEmpty else { continue }
            let (part, score) = options[Int(rng.unit() * Float(options.count)) % options.count]
            // With fewer, the ones just heard may come back, but the others go first.
            guard rng.chance((score * score + 0.05) * (stale.contains(part.path) ? 0.08 : 1)), !used.contains(part.fileName),
                  !out.contains(where: { $0.features.isSameSound(as: part.features) }) else { continue }
            used.insert(part.fileName); out.append(part)
        }
        for (part, _) in scored.filter({ !stale.contains($0.0.path) }) + scored.filter({ stale.contains($0.0.path) }).shuffled(using: &rng) where out.count < count && !used.contains(part.fileName)
            && !out.contains(where: { $0.features.isSameSound(as: part.features) }) {
            used.insert(part.fileName); out.append(part)
        }
        // Too few different sounds: deal them out again, in a new order each time, so that asking for new sounds
        // still changes something. The machinist gives each copy its own note.
        while out.count < count { out += scored.map(\.0).shuffled(using: &rng).prefix(count - out.count) }
        return out
    }
}
