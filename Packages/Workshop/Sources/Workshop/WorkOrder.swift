import Foundation

/// A saved groove. It names and describes its parts but holds no audio: on another Mac each part is
/// replaced by the nearest sound that Mac has.
public struct WorkOrder: Codable, Sendable, Equatable {
    public static let currentVersion = 1
    public var version = currentVersion
    public var groove: Groove
    public var parts: [Spec?]
    /// Name of the only app used, when the bench was limited to one.
    public var scope: String?
    /// The keys whose sounds were kept.
    public var kept: [Int]?

    public struct Spec: Codable, Sendable, Equatable {
        public var name: String
        public var file: String
        public var source: String
        public var path: String
        public var bytes: Int
        public var features: Features
        /// Which copy it is, when the same sound sits on several keys.
        public var copy: Int?
    }

    public enum Failure: LocalizedError, Equatable {
        case unreadable, newer, empty
        public var errorDescription: String? {
            switch self {
            case .unreadable: "This work order is damaged or is not a work order."
            case .newer: "This work order was made by a newer version of Percussive Maintenance."
            case .empty: "There are no sounds on the bench to rebuild this work order with."
            }
        }
        public var recoverySuggestion: String? {
            switch self {
            case .unreadable: "Ask whoever sent it for a fresh copy."
            case .newer: "Update the app, then open it again."
            case .empty: "Wait for the search to finish, then open it again."
            }
        }
    }

    public init(groove: Groove, kit: Kit, scope: String?) {
        self.groove = groove
        self.scope = scope
        kept = kit.kept.isEmpty ? nil : kit.kept.sorted()
        // Home folder paths carry the user's name. Nobody else can use them, so they stay here.
        let home = NSHomeDirectory()
        parts = kit.parts.enumerated().map { key, p in
            p.map { Spec(name: $0.name, file: $0.fileName, source: $0.source.name,
                         path: $0.path.hasPrefix(home) ? $0.fileName : $0.path, bytes: $0.bytes, features: $0.features, copy: kit.copy(key) > 0 ? kit.copy(key) : nil) }
        }
    }

    public func encoded() throws -> Data {
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try e.encode(self)
    }

    public static func decode(_ data: Data) throws -> WorkOrder {
        struct Version: Decodable { var version: Int }
        guard let v = try? JSONDecoder().decode(Version.self, from: data) else { throw Failure.unreadable }
        guard v.version <= currentVersion else { throw Failure.newer }
        guard let o = try? JSONDecoder().decode(WorkOrder.self, from: data),
              o.parts.count == keyCount, o.groove.isValid else { throw Failure.unreadable }
        return o
    }

    /// Rebuilds the kit from local sounds. `matched` counts the parts found exactly, and `guessed` are the keys of the others,
    /// which take the nearest of the `standIns`: a sound may be there without being fit to stand in for another.
    public func rebuild(from pool: [Part], standIns: [Part]? = nil) throws -> (kit: Kit, matched: Int, replaced: Int, guessed: [Int]) {
        guard !pool.isEmpty else { throw Failure.empty }
        var kit = Kit(), matched = 0, guessed: [Int] = [], used = Set<String>()
        let byPath = Dictionary(pool.map { ($0.path, $0) }, uniquingKeysWith: { a, _ in a })
        let byFile = Dictionary(grouping: pool) { "\($0.fileName)|\($0.bytes)" }
        for (key, spec) in parts.enumerated() {
            guard let spec else { continue }
            // Two folders can each hold a "kick.wav" of one size. What it sounds like settles it.
            if let p = byPath[spec.path] ?? byFile["\(spec.file)|\(spec.bytes)"]?.min(by: { $0.features.distance(to: spec.features) < $1.features.distance(to: spec.features) }) {
                kit.parts[key] = p; used.insert(p.path); matched += 1
                if let c = spec.copy, (1..<Family.of(key: key).keyRange.count).contains(c) { kit.settled = (kit.settled ?? [:]).merging([key: .init(path: p.path, copy: c)]) { $1 } }
            }
        }
        for (key, spec) in parts.enumerated() where kit.parts[key] == nil {
            guard let spec, let p = KitBuilder.nearest(to: spec.features, family: .of(key: key), in: standIns ?? pool, avoiding: used) else { continue }
            kit.parts[key] = p; used.insert(p.path); guessed.append(key)
        }
        kit.kept = Set((kept ?? []).filter { kit.parts.indices.contains($0) && kit.parts[$0] != nil })
        return (kit, matched, guessed.count, guessed)
    }
}
