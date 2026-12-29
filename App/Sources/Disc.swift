import SwiftUI
import Workshop

/// A cam drawn small, for lists and notes. The bench draws its own in Metal.
struct Disc: View {
    var cam: Cam
    var family: Family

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
        let base = Self.color(family), lit = base.mix(with: .white, by: 0.42), dim = base.mix(with: .black, by: 0.18)
        Outline(cam: cam)
            .fill(AngularGradient(colors: [dim, lit, base, dim, lit, base, dim], center: .center, angle: .degrees(-60)))
            .overlay { Outline(cam: cam).stroke(base.mix(with: .black, by: 0.35), lineWidth: 0.5) }
            .overlay { GeometryReader { g in Circle().fill(.black.opacity(0.55)).frame(width: g.size.width * 0.13, height: g.size.width * 0.13).position(x: g.size.width / 2, y: g.size.height / 2) } }
            .accessibilityHidden(true)
    }
}

/// The disc of any sound on this Mac, cut when it is first looked at. Turns once when `turns` changes.
struct SoundDisc: View {
    var part: Part
    var size: CGFloat
    var turns = 0
    @State private var cut: Cutter.Blank?
    @State private var angle = 0.0

    var body: some View {
        ZStack {
            if let cut {
                Disc(cam: cut.cam, family: cut.family).rotationEffect(.degrees(angle)).transition(.opacity)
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
        .onChange(of: turns) { turn() }
        .onAppear { if turns > 0 { turn() } }
    }

    private func turn() {
        guard !Comfort.isCalm else { return }
        angle = 0
        withAnimation(.linear(duration: max(0.2, min(10, part.features.duration - part.features.onset)))) { angle = 360 }
    }
}

/// Measures outlines off the main thread and remembers them.
@MainActor final class Cutter {
    struct Blank: Sendable { var cam: Cam; var family: Family }
    static let shared = Cutter()
    private var done: [String: Blank] = [:]

    func ready(_ p: Part) -> Blank? { done[p.path] }

    func cut(_ p: Part) async -> Blank? {
        if let d = done[p.path] { return d }
        let made = await Task.detached(priority: .userInitiated) {
            Machinist.original(p).map { Blank(cam: $0.cam, family: p.features.bestFamily) }
        }.value
        if done.count > 3000 { done.removeAll() }
        done[p.path] = made
        return made
    }
}
