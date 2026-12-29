import SwiftUI
import Workshop

struct BenchView: View {
    @Bindable var bench: Bench
    @State private var dragged: String?
    @State private var letters = KeyMap.letters()
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        HStack(spacing: 0) {
            GeometryReader { geo in
                let plan = BenchLayout(size: geo.size), z = plan.enlarge
                ZStack(alignment: .topLeading) {
                    Stage(bench: bench, letters: letters, version: bench.undoVersion, isBesideCatalogue: bench.isCatalogueOpen, dragged: $dragged)
                    Lettering(plan: plan, letters: letters)
                    Nameplate(bench: bench, dragged: dragged)
                        .frame(width: plan.width, height: 64 * z, alignment: .topLeading)
                        .offset(x: plan.left, y: max(40, plan.bedTop - 22 * z - 62 * z))
                    Controls(bench: bench, compact: plan.width < 930 * z)
                        .frame(width: plan.width, height: 44 * z)
                        .offset(x: plan.left, y: min(geo.size.height - (12 + 44) * z, plan.railTop + plan.laneHeight * 5 + 16 * z))
                }
                .environment(\.enlarge, z)
            }
            .frame(minWidth: 820)
            if bench.isCatalogueOpen {
                Catalogue(bench: bench).frame(width: 304).transition(.move(edge: .trailing))
            }
        }
        .background(Color.bed)
        .ignoresSafeArea()
        .animation(calm ? nil : .spring(duration: 0.38, bounce: 0.08), value: bench.isCatalogueOpen)
        .onReceive(DistributedNotificationCenter.default().publisher(for: .init("com.apple.Carbon.TISNotifySelectedKeyboardInputSourceChanged"))) { _ in letters = KeyMap.letters() }
    }
}

/// Key letters and lane names, stamped into the enamel.
private struct Lettering: View {
    var plan: BenchLayout
    var letters: [String]
    var body: some View {
        Canvas { g, _ in
            let size = max(11, plan.pitch * 0.148)
            for k in 0..<keyCount {
                let c = plan.well(k)
                g.draw(Text(letters[k]).font(.stamped(size)).foregroundStyle(Color.ink), at: CGPoint(x: c.x - plan.pitch * 0.415, y: c.y + plan.pitch * 0.355))
            }
            for f in Family.allCases {
                g.draw(Text(f.name).font(.stamped(min(24, max(12, plan.laneHeight * 0.52)))).foregroundStyle(Color.ink),
                       at: CGPoint(x: plan.left, y: plan.hole(f.rawValue, 0).y), anchor: .leading)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Says what you just hit and where it came from.
struct Nameplate: View {
    @Bindable var bench: Bench
    var dragged: String?
    @Environment(\.enlarge) private var z

    private struct Words: Equatable { var title: String; var line: String; var short: String?; var icon: Source?; var isProblem = false }

    private var words: Words {
        let lib = bench.library
        if let dragged { return Words(title: dragged, line: "Let go to put it on the bench.") }
        if let name = bench.isStripping { return Words(title: name, line: "Opening it up to look for sounds.") }
        if lib.phase == .looking { return Words(title: lib.passing?.name ?? "Opening up this Mac", line: lib.passing.map { "Looking inside \($0.source.name)" } ?? "Looking for the sounds inside your apps.", icon: lib.passing?.source) }
        if let n = bench.notice { return Words(title: n.title, line: n.line, isProblem: n.isProblem) }
        if let held = bench.held { return Words(title: held.name, line: "Press the key it should live on, or Escape to put it back.", icon: held.source) }
        if let k = bench.shown, let p = bench.kit.parts[k] {
            return Words(title: p.name, line: describe(p, key: k), icon: p.source)
        }
        if !bench.isReady { return Words(title: "Percussive Maintenance", line: "Getting the parts out.") }
        return Words(title: "Press any key", line: "\(lib.count.formatted()) sounds were hiding in \(lib.shelves.count) places on this Mac. Forty of them are under your fingers.",
                     short: "Forty of \(lib.count.formatted()) hidden sounds are under your fingers.")
    }

    private func describe(_ p: Part, key: Int) -> String {
        var s = "from \(p.source.name)"
        if let r = bench.library.verdicts[p.path]?.resembles.first { s += ", sounds like: \(r)" }
        if let hz = Machinist.note(forKey: key), let made = bench.sound(key) {
            let played = Double(p.features.pitch) * made.ratio
            s += ", tuned to \(Self.note(played > 0 ? played : hz))"
        }
        return s
    }

    static func note(_ hz: Double) -> String {
        let n = Int((69 + 12 * log2(hz / 440)).rounded())
        return ["C", "C sharp", "D", "D sharp", "E", "F", "F sharp", "G", "G sharp", "A", "A sharp", "B"][((n % 12) + 12) % 12] + "\(n / 12 - 1)"
    }

    var body: some View {
        let w = words
        HStack(alignment: .top, spacing: 14) {
            if let icon = w.icon {
                // Mac icons carry their own margin; let the drawing, not the box, meet the left edge.
                SourceIcon(source: icon, size: 62 * z).padding(.leading, -6 * z).padding(.top, -4 * z)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(w.title).font(.stamped(34 * z)).foregroundStyle(Color.ink).lineLimit(1).truncationMode(.middle).minimumScaleFactor(0.6)
                HStack(spacing: 5) {
                    if w.isProblem { Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 12 * z)).foregroundStyle(Color.ink) }
                    ViewThatFits(in: .horizontal) {
                        Text(w.line).lineLimit(1).fixedSize()
                        Text(w.short ?? w.line).lineLimit(1).truncationMode(.tail)
                    }
                    .font(.system(size: 14 * z)).foregroundStyle(w.isProblem ? Color.ink : .inkSoft)
                }
            }
            .layoutPriority(1)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.updatesFrequently)
            Spacer(minLength: 20)
            Whereabouts(bench: bench)
        }
    }
}

/// How many sounds, from where, and the way into the catalogue.
private struct Whereabouts: View {
    @Bindable var bench: Bench
    @Environment(\.enlarge) private var z
    var body: some View {
        VStack(alignment: .trailing, spacing: 0) {
            if bench.library.phase == .looking {
                Text("\(bench.library.count.formatted()) sounds").font(.stamped(20 * z)).monospacedDigit().foregroundStyle(Color.ink).padding(.top, 9)
            } else if bench.isReady {
                Button { bench.isCatalogueOpen.toggle() } label: {
                    HStack(spacing: 8) {
                        Text(bench.scope.map { "Only \($0.name)" } ?? "\(bench.library.count.formatted()) sounds")
                        Image(systemName: "sidebar.trailing").font(.system(size: 14 * z, weight: .medium))
                    }
                }
                .buttonStyle(PlateButtonStyle())
                .help(bench.isCatalogueOpen ? "Close the catalogue" : "Open the catalogue of every sound found")
                .accessibilityLabel(bench.isCatalogueOpen ? "Close catalogue" : "Open catalogue")
                .accessibilityValue(bench.scope.map { "Using only \($0.name)" } ?? "\(bench.library.count) sounds")
                .padding(.trailing, -13 * z)
                if bench.scope != nil {
                    Button("Use everything again") { bench.use(only: nil) }.buttonStyle(LineButtonStyle())
                } else if let line = newcomerLine {
                    Button(line) { bench.tryNewcomers() }.buttonStyle(LineButtonStyle()).help("Put the new sounds on the keys that suit them")
                }
            }
        }
        .fixedSize()
    }
    private var newcomerLine: String? {
        let n = bench.library.newcomers
        guard let first = n.first else { return nil }
        let places = Set(n.map(\.source)).count
        return "Try \(n.count) new \(n.count == 1 ? "sound" : "sounds") from \(places == 1 ? first.source.name : "\(places) places")"
    }
}

struct LineButtonStyle: ButtonStyle {
    @Environment(\.enlarge) private var z
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 14 * z)).foregroundStyle(Color.inkSoft).underline(true, color: .inkSoft.opacity(0.5))
            .opacity(configuration.isPressed ? 0.6 : 1).contentShape(Rectangle())
    }
}

private struct Controls: View {
    @Bindable var bench: Bench
    var compact: Bool
    @Environment(\.enlarge) private var z
    var body: some View {
        HStack(spacing: 4) {
            Button { bench.toggleRunning() } label: {
                HStack(spacing: 9) { Text(bench.isRunning ? "Stop" : "Start").frame(minWidth: 40 * z); Legend(text: "space", inverted: true) }
            }
            .buttonStyle(PlateButtonStyle(filled: true)).padding(.trailing, 6)
            Button { bench.newParts() } label: { HStack(spacing: 9) { Text("New parts"); if !compact { Legend(text: "return") } } }
                .buttonStyle(PlateButtonStyle()).help("Swap every part you have not kept")
            Button { bench.newGroove() } label: { HStack(spacing: 9) { Text("New groove"); if !compact { Legend(text: "⇧ return") } } }
                .buttonStyle(PlateButtonStyle()).help("Keep the parts, change what they play")
            Button { bench.toggleRecording() } label: {
                HStack(spacing: 9) {
                    Image(systemName: bench.isRecording ? "record.circle.fill" : "record.circle").font(.system(size: 15 * z, weight: .medium))
                    Text(bench.isRecording ? "Recording" : "Record")
                    if !compact { Legend(text: "⌘R") }
                }
            }
            .buttonStyle(PlateButtonStyle(tint: bench.isRecording ? .record : .ink))
            .help("Write what you play into the rail").accessibilityAddTraits(bench.isRecording ? .isSelected : [])
            Spacer(minLength: 8)
            Text(bench.groove.name).font(.stamped(16 * z)).foregroundStyle(Color.ink).lineLimit(1).padding(.trailing, 8)
                .accessibilityLabel("Groove: \(bench.groove.name)")
            DragNumber(label: "Tempo", text: "\(Int(bench.groove.tempo))", help: "Drag up or down, or use the up and down arrow keys",
                       value: bench.groove.tempo, perPoint: 0.4, step: 1, set: bench.setTempo)
            DragNumber(label: "Swing", text: "\(Int((bench.groove.swing * 100).rounded()))%", help: "Drag up or down, or use the left and right arrow keys",
                       value: bench.groove.swing, perPoint: 0.006, step: 0.05, set: bench.setSwing).padding(.trailing, -8)
        }
        .disabled(!bench.isReady)
        .opacity(bench.isReady ? 1 : 0)
        .animation(.easeOut(duration: 0.3), value: bench.isReady)
    }
}

/// The app's own icon. Parts of the system have none worth showing, so they get a plate with a gear.
struct SourceIcon: View {
    var source: Source
    var size: CGFloat
    var body: some View {
        Group {
            if source.isApp, IconCache.hasIcon(source.path) { Image(nsImage: IconCache.icon(source.path)).resizable() } else {
                // Proportions of the Mac icon grid: the plate fills 412 of 512 points.
                RoundedRectangle(cornerRadius: size * 0.18, style: .continuous).fill(Color.ink)
                    .overlay { Image(systemName: "gearshape.2.fill").font(.system(size: size * 0.36, weight: .medium)).foregroundStyle(Color.bed) }
                    .padding(size * 0.098)
            }
        }
        .frame(width: size, height: size).accessibilityHidden(true)
    }
}

@MainActor enum IconCache {
    private static var icons: [String: NSImage] = [:]
    private static var known: [String: Bool] = [:]
    /// Some helpers inside macOS come without an icon, and the generic one says nothing.
    static func hasIcon(_ path: String) -> Bool {
        if let k = known[path] { return k }
        let info = NSDictionary(contentsOfFile: path + "/Contents/Info.plist") ?? NSDictionary(contentsOfFile: path + "/Info.plist")
        let k = info.map { $0["CFBundleIconFile"] != nil || $0["CFBundleIconName"] != nil || $0["CFBundleIcons"] != nil || $0["UIDeviceFamily"] != nil } ?? true
        known[path] = k
        return k
    }
    static func icon(_ path: String) -> NSImage {
        if let i = icons[path] { return i }
        let i = NSWorkspace.shared.icon(forFile: path)
        icons[path] = i
        return i
    }
}
