import SwiftUI
import Workshop

/// A cam drawn small, for lists and notes. The bench draws its own in Metal.
struct Disc: View {
    var cam: Cam
    var metal: Color

    static func color(_ f: Family) -> Color {
        let h: UInt32 = [0xD9A21B, 0xB9BFC3, 0xC93A22, 0x2B62A8, 0x2F8A5B][f.rawValue]
        return Color(.sRGB, red: Double(h >> 16 & 255) / 255, green: Double(h >> 8 & 255) / 255, blue: Double(h & 255) / 255)
    }

    private struct Outline: Shape {
        var cam: Cam
        func path(in r: CGRect) -> Path {
            Path { p in
                let R = min(r.width, r.height) / 2 / CGFloat(CamBaker.core + CamBaker.reach), n = cam.radius.count
                for i in stride(from: 0, to: n, by: r.width < 40 ? 4 : 1) {
                    let a = CGFloat(i) / CGFloat(n - 1) * 2 * .pi, d = CGFloat(CamBaker.core + CamBaker.reach * cam.radius[i]) * R
                    let at = CGPoint(x: r.midX + sin(a) * d, y: r.midY - cos(a) * d)
                    if i == 0 { p.move(to: at) } else { p.addLine(to: at) }
                }
                p.closeSubpath()
            }
        }
    }

    var body: some View {
        // The same two wedges of light as on the bench, one broad and one narrow, on dark metal.
        let lit = metal.mix(with: .white, by: 0.55), dim = metal.mix(with: .black, by: 0.34), thin = metal.mix(with: .white, by: 0.12)
        let half: [(Color, Double)] = [(lit, 0), (metal, 0.035), (dim, 0.085), (dim, 0.155), (thin, 0.183), (dim, 0.21), (dim, 0.415), (metal, 0.465)]
        let stops = half.map { Gradient.Stop(color: $0.0, location: $0.1) } + half.map { Gradient.Stop(color: $0.0, location: $0.1 + 0.5) } + [.init(color: lit, location: 1)]
        let turned = AngularGradient(gradient: Gradient(stops: stops), center: .center, angle: .degrees(-56))
        let steel = AngularGradient(colors: [Color(white: 0.75), Color(white: 0.25), Color(white: 0.75), Color(white: 0.25), Color(white: 0.75)], center: .center, angle: .degrees(-56))
        GeometryReader { g in
            let w = g.size.width, middle = CGPoint(x: w / 2, y: g.size.height / 2)
            if w < 50 { Outline(cam: cam).fill(turned) } else {
                // Large enough to show how it was made: a chamfer, the marks of the lathe, and the screw that holds it.
                Outline(cam: cam).fill(turned.shadow(.inner(color: .white.opacity(0.7), radius: 0.6, x: 0.9, y: 1.1)).shadow(.inner(color: .black.opacity(0.45), radius: 1, x: -1, y: -1.2)))
                    .shadow(color: .black.opacity(0.35), radius: 3, x: 1.5, y: 2.5)
                ForEach(2..<7) { i in Circle().stroke(.black.opacity(0.10), lineWidth: 0.7).frame(width: w * CGFloat(i) * 0.13).position(middle) }
                    .mask { Outline(cam: cam) }
            }
            Outline(cam: cam).stroke(metal.mix(with: .black, by: 0.35), lineWidth: 0.5)
            Circle().fill(Color(white: 0.10)).frame(width: w * 0.13, height: w * 0.13).position(middle)
            if w >= 50 {
                Circle().fill(steel).frame(width: w * 0.105, height: w * 0.105).position(middle)
                Rectangle().fill(Color(white: 0.04)).frame(width: w * 0.022, height: w * 0.105).position(middle)
            }
        }
        .accessibilityHidden(true)
    }

    /// How much of the frame stays empty below the disc.
    static func room(below cam: Cam, in size: CGFloat) -> CGFloat {
        let full = Double(CamBaker.core + CamBaker.reach), turn = 2 * Double.pi / Double(max(1, cam.radius.count - 1))
        var low = 0.0
        for (i, r) in cam.radius.enumerated() { low = max(low, -cos(Double(i) * turn) * Double(CamBaker.core + CamBaker.reach * r)) }
        return size / 2 * (1 - low / full)
    }

    /// Where the outline begins, measured from the top of the frame.
    static func start(of cam: Cam, in size: CGFloat) -> CGFloat {
        size / 2 * (1 - CGFloat(CamBaker.core + CamBaker.reach * (cam.radius.first ?? 0)) / CGFloat(CamBaker.core + CamBaker.reach))
    }
}

/// The disc of any sound on this Mac, cut when it is first looked at. Turns once, for as long as its sound lasts, when `turns` changes.
/// It is bare metal: a sound gets its colour, and its final cut, from the row it is put on.
struct SoundDisc: View {
    var part: Part
    var size: CGFloat
    var turns = 0
    var isInverted = false
    @State private var cut: Cam?
    @State private var started: Date?

    var body: some View {
        ZStack {
            if let cut {
                let disc = Disc(cam: cut, metal: isInverted ? .bed.mix(with: .ink, by: 0.18) : .ink.mix(with: .bed, by: 0.30))
                Group {
                    // By the clock, since a running animation cannot be relied on to stop when it should.
                    if let started {
                        TimelineView(.animation) { t in disc.rotationEffect(.degrees(360 * min(1, max(0, t.date.timeIntervalSince(started) / Machinist.originalSeconds(part))))) }
                    } else { disc }
                }.transition(.opacity)
            } else {
                Circle().fill(Color.ink.opacity(0.12)).padding(size * 0.3)
            }
        }
        .frame(width: size, height: size)
        .task(id: part.path) {
            if let ready = Cutter.shared.ready(part) { cut = ready; return }
            cut = nil
            // Rows that only fly past are not worth cutting.
            try? await Task.sleep(for: .milliseconds(60))
            guard !Task.isCancelled else { return }
            let made = await Cutter.shared.cut(part)
            if !Task.isCancelled { cut = made }
        }
        .task(id: turns) {
            guard turns > 0, !Comfort.isCalm else { started = nil; return }
            started = .now
            try? await Task.sleep(for: .seconds(Machinist.originalSeconds(part)))
            if !Task.isCancelled { started = nil }
        }
    }
}

/// Measures outlines off the main thread and remembers them.
@MainActor final class Cutter {
    static let shared = Cutter()
    private var done: [String: Cam] = [:]

    func ready(_ p: Part) -> Cam? { done[p.path] }

    func cut(_ p: Part) async -> Cam? {
        if let d = done[p.path] { return d }
        let made = await Task.detached(priority: .userInitiated) {
            Machinist.original(p)?.cam
        }.value
        if done.count > 3000 { done.removeAll() }
        done[p.path] = made
        return made
    }
}
