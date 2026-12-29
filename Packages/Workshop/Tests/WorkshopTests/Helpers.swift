import AVFoundation
import Foundation
@testable import Workshop

let rate = 48_000.0

func tone(_ hz: Double, seconds: Double, decay: Double = 6, amp: Float = 0.6) -> [Float] {
    (0..<Int(seconds * rate)).map { i in
        let t = Double(i) / rate
        return amp * Float((sin(2 * .pi * hz * t) + 0.3 * sin(4 * .pi * hz * t)) / 1.3 * exp(-t * decay))
    }
}

func hiss(seconds: Double, decay: Double, amp: Float = 0.6, seed: UInt64 = 1) -> [Float] {
    var r = SeededRNG(seed)
    return (0..<Int(seconds * rate)).map { amp * (r.unit() * 2 - 1) * Float(exp(-Double($0) / rate * decay)) }
}

func silence(_ s: Double) -> [Float] { .init(repeating: 0, count: Int(s * rate)) }

func rms(_ x: ArraySlice<Float>) -> Float { (x.reduce(0) { $0 + $1 * $1 } / Float(max(x.count, 1))).squareRoot() }

struct TempDir {
    let url: URL
    init() throws {
        url = FileManager.default.temporaryDirectory.appending(path: "workshop-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }
    func remove() { try? FileManager.default.removeItem(at: url) }
    @discardableResult func wav(_ name: String, _ x: [Float]) throws -> String {
        let u = url.appending(path: name)
        try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Exporter.write(left: x, right: x, to: u)
        return u.path
    }
    func part(_ name: String, _ x: [Float], app: String = "Test") throws -> Part {
        let p = try wav(name, x)
        return Part(path: p, bytes: x.count, source: Source(name: app, path: "/x/\(app).app", isApp: true), features: Analyzer.analyze(path: p)!)
    }
}

func fakePool(_ n: Int, seed: UInt64 = 3) -> [Part] {
    var r = SeededRNG(seed)
    return (0..<n).map { i in
        let pitched = r.chance(0.4)
        return Part(path: "/Applications/App\(i % 17).app/Contents/Resources/s\(i).aif", bytes: 1000 + i,
             source: Source(name: "App\(i % 17)", path: "/Applications/App\(i % 17).app", isApp: true),
             features: Features(duration: 0.5, hit: Double(0.03 + r.unit() * 0.8), onset: 0, peak: 0.5,
                                brightness: 100 * pow(2, r.unit() * 7), weight: r.unit() * r.unit(), noisiness: r.unit(),
                                pitch: pitched ? 80 * pow(2, r.unit() * 4) : 0, clarity: pitched ? 0.99 : r.unit() * 0.7, decay: r.unit()))
    }
}
