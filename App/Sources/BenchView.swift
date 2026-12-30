import SwiftUI
import Workshop

struct BenchView: View {
    @Bindable var bench: Bench
    @State private var dragged: String?
    @State private var letters = KeyMap.letters()
    @State private var drawer = Drawer()

    var body: some View {
        HStack(spacing: 0) {
            GeometryReader { geo in
                let plan = BenchLayout(size: geo.size), z = plan.enlarge
                ZStack(alignment: .topLeading) {
                    Stage(bench: bench, letters: letters, version: bench.undoVersion, isBesideCatalogue: bench.isCatalogueOpen, dragged: $dragged)
                    Lettering(plan: plan, letters: letters, isAsking: bench.held != nil, pointed: bench.pointed, muted: bench.groove, pointedRow: bench.pointedRow, shown: bench.notice == nil && bench.held == nil ? bench.shown : nil)
                    Nameplate(bench: bench, letters: letters, dragged: dragged)
                        .frame(width: plan.width, height: 64 * z, alignment: .topLeading)
                        .offset(x: plan.left, y: max(40, plan.bedTop - 22 * z - 62 * z))
                    Controls(bench: bench)
                        .frame(width: plan.width, height: 44 * z)
                        .offset(x: plan.left, y: min(geo.size.height - (12 + 44) * z, plan.railTop + plan.laneHeight * 5 + 16 * z))
                }
                .environment(\.enlarge, z).environment(\.isTyping, bench.isTyping)
            }
            .frame(width: drawer.benchWidth)
            if drawer.isShown {
                Catalogue(bench: bench).frame(width: Drawer.width).transition(.move(edge: .trailing))
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Color.bed)
        .ignoresSafeArea()
        .onChange(of: bench.isCatalogueOpen) { _, open in drawer.slide(open: open) }
        .onReceive(DistributedNotificationCenter.default().publisher(for: .init("com.apple.Carbon.TISNotifySelectedKeyboardInputSourceChanged"))) { _ in letters = KeyMap.letters() }
    }
}

/// The catalogue is a drawer in the side of the machine: the window grows to make room, so the keys stay where they are.
@MainActor @Observable final class Drawer {
    static let width: CGFloat = 304
    private(set) var isShown = false
    /// Holds the bench still while the window changes size around it.
    private(set) var benchWidth: CGFloat?
    @ObservationIgnored private var didWiden = false
    @ObservationIgnored private var narrow: CGFloat = 0
    @ObservationIgnored private var turn = 0
    private static weak var current: Drawer?

    init() { Self.current = self }

    /// The catalogue may have been opened or closed in full screen, where the window could not follow.
    func leftFullScreen() {
        guard let w = NSApp.windows.first(where: { $0.identifier?.rawValue == "bench" }) else { return }
        if !isShown { w.contentMinSize.width = 820 }
        if isShown, !didWiden { slide(open: true) } else if !isShown, didWiden {
            didWiden = false
            var f = w.frame
            f.size.width = max(820, f.width - Self.width)
            w.setFrame(f, display: true)
        }
    }

    static func leftFullScreen() { current?.leftFullScreen(); beforeFullScreen = nil }
    static func entersFullScreen(_ w: NSWindow) { beforeFullScreen = frame(of: w) }
    private static var beforeFullScreen: String?

    /// How the window should come back: without the room it made for the catalogue, or it would grow with every launch.
    static func frame(of w: NSWindow) -> String {
        if w.styleMask.contains(.fullScreen), let b = beforeFullScreen { return b }
        guard let d = current, d.isShown, d.didWiden else { return w.frameDescriptor }
        var f = w.frameDescriptor.split(separator: " ").map(String.init)
        guard f.count > 3 else { return w.frameDescriptor }
        f[2] = String(Int(max(820, w.frame.width - width)))
        return f.joined(separator: " ")
    }

    func slide(open: Bool) {
        guard let w = NSApp.windows.first(where: { $0.identifier?.rawValue == "bench" }) else { isShown = open; return }
        let isSliding = benchWidth != nil, calm = Comfort.isCalm
        turn += 1
        let mine = turn
        // In full screen the window cannot follow. `leftFullScreen` settles it later.
        if w.styleMask.contains(.fullScreen) { benchWidth = nil; withAnimation(calm ? nil : .spring(duration: 0.38, bounce: 0.08)) { isShown = open }; return }
        var f = w.frame
        if open {
            if !isSliding { narrow = f.width }
            let room = w.screen?.visibleFrame ?? f
            f.size.width = narrow + Self.width
            didWiden = f.width <= room.width
            w.contentMinSize.width = min(820 + Self.width, room.width)
            guard didWiden else { benchWidth = nil; withAnimation(calm ? nil : .spring(duration: 0.38, bounce: 0.08)) { isShown = true }; return }
            f.origin.x = max(room.minX, min(f.minX, room.maxX - f.width))
            isShown = true
        } else {
            w.contentMinSize.width = 820
            guard didWiden else { benchWidth = nil; withAnimation(calm ? nil : .spring(duration: 0.38, bounce: 0.08)) { isShown = false }; return }
            // The user may have resized the window since.
            if !isSliding { narrow = max(820, f.width - Self.width) }
            f.size.width = narrow
            didWiden = false
        }
        benchWidth = narrow
        NSAnimationContext.runAnimationGroup { c in
            c.duration = calm ? 0 : 0.3
            c.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.25, 1)
            w.animator().setFrame(f, display: true)
        } completionHandler: {
            MainActor.assumeIsolated {
                guard mine == self.turn else { return }
                self.benchWidth = nil
                self.isShown = open
            }
        }
    }
}

/// Key letters and lane names, stamped into the enamel.
private struct Lettering: View {
    var plan: BenchLayout
    var letters: [String]
    /// Every key is a possible answer.
    var isAsking = false
    /// The key of the peg under the pointer.
    var pointed: Int?
    var muted: Groove
    var pointedRow: Family?
    /// The key the nameplate is talking about.
    var shown: Int?
    var body: some View {
        Canvas { g, _ in
            let size = max(11, plan.pitch * 0.148)
            for k in 0..<keyCount {
                let c = plan.well(k), at = CGPoint(x: c.x - plan.pitch * 0.435, y: c.y + plan.pitch * 0.385), isShown = isAsking || (pointed.map { $0 == k } ?? (k == shown))
                if isShown { g.fill(Path(roundedRect: CGRect(x: at.x - size * 0.68, y: at.y - size * 0.68, width: size * 1.36, height: size * 1.36), cornerRadius: size * 0.32), with: .color(.ink)) }
                // Commas and full stops would be specks at the size of a letter.
                let isSpeck = letters[k].count == 1 && ",.;:'`\"-".contains(letters[k]), isTall = ";:".contains(letters[k]), font = Font.stamped(isSpeck ? size * (isTall ? 1.55 : 2.2) : size)
                g.draw(Text(letters[k]).font(font).foregroundStyle(isShown ? Color.bed : .ink), at: CGPoint(x: at.x, y: at.y - (isSpeck ? (isTall ? size * 0.16 : size * 0.58) : 0)))
            }
            for f in Family.allCases {
                g.draw(Text(f.name).font(.stamped(min(24, max(12, plan.laneHeight * 0.52)))).foregroundStyle(muted.isMuted(f) ? Color.inkSoft : .ink)
                    .strikethrough(muted.isMuted(f)).underline(f == pointedRow && !muted.isMuted(f)),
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
    var letters: [String]
    var dragged: String?
    @Environment(\.enlarge) private var z

    private struct Words: Equatable { var title: String; var line: String; var short: String?; var icon: Source?; var key: Int?; var isProblem = false }

    private var words: Words {
        let lib = bench.library
        if let dragged { return Words(title: dragged, line: "Let go to put it on the bench.") }
        if let name = bench.isStripping { return Words(title: name, line: "Opening it up to look for sounds.") }
        if lib.phase == .looking { return Words(title: "Looking for sounds", line: lib.passing.map { "“\($0.title)” was inside \($0.source.name). Nothing leaves this Mac." } ?? "Every app on this Mac may have some. Nothing leaves it.", icon: lib.passing?.source) }
        if let n = bench.notice { return Words(title: n.title, line: n.line, isProblem: n.isProblem) }
        if let held = bench.held { return Words(title: held.title, line: "Press the key it should live on, where it is trimmed to suit the row. Escape puts it back.", short: "Press the key it should live on. Escape puts it back.", icon: held.source) }
        if let p = bench.plate {
            // The icon has said "from" already.
            let short = describe(p).dropFirst(5).replacingOccurrences(of: ", tuned to ", with: ", ").replacing(/, \d+ semitones up/, with: "")
            return Words(title: p.part.title, line: describe(p), short: short, icon: p.part.source, key: p.key)
        }
        if !bench.isReady { return Words(title: "Percussive Maintenance", line: bench.stage.parts.contains { $0.hasCam } ? "Choosing forty of \(lib.count.formatted()) sounds." : "Getting the sounds out.") }
        if let only = bench.scope, let n = lib.shelves.first(where: { $0.source == only })?.parts.count {
            return Words(title: "Press any key", line: n == 1 ? "One sound from \(only.name), under every key." : n < keyCount ? "\(n) sounds from \(only.name), spread over forty keys." : "Forty of the \(n.formatted()) sounds inside \(only.name) are under your fingers.", icon: only)
        }
        let places = lib.places == 1 ? "one place" : "\(lib.places) places"
        if lib.count < keyCount {
            return Words(title: "Press any key", line: "\(lib.count == 1 ? "One sound was" : "\(lib.count) sounds were") hiding in \(places), so every key has a relative of \(lib.count == 1 ? "it" : "one").")
        }
        return Words(title: "Press any key", line: "\(lib.count.formatted()) different sounds were hiding in \(places) on this Mac. Forty of them are under your fingers.",
                     short: "Forty of \(lib.count.formatted()) hidden sounds are under your fingers.")
    }

    private func describe(_ plate: Bench.Plate) -> String {
        let p = plate.part, key = plate.key
        var s = "From \(p.source.name)"
        // One sound on several keys looks the same on each, so say it before anyone wonders.
        if plate.copy > 0 { s += ", copy \(plate.copy + 1)" } else if let r = bench.library.verdicts[p.path]?.resembles.first { s += ", sounds like \(Plain.words(r))" }
        if let hz = Machinist.note(forKey: key), let ratio = plate.ratio {
            let played = Double(p.features.pitch) * ratio
            s += ", tuned to \(Self.note(played > 0 ? played : hz))"
        } else if [.ticks, .snaps].contains(Family.of(key: key)), case let n = plate.copy, n > 0 {
            s += ", \(2 * n) semitones up"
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
            if let held = bench.held, bench.notice == nil {
                // As large as the drawing in an app's icon, in the same place, so the title stays where it is.
                SoundDisc(part: held, size: 51 * z, turns: 1).id(held.path).frame(width: 56 * z, height: 56 * z, alignment: .topLeading)
            } else if let icon = w.icon {
                // Mac icons carry their own margin; let the drawing, not the box, meet the left edge.
                SourceIcon(source: icon, size: 62 * z).padding(.leading, -6 * z).padding(.top, -4 * z)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(w.title).font(.stamped(34 * z)).help(w.key.flatMap { bench.kit.parts[$0]?.fileName } ?? w.title).foregroundStyle(Color.ink).lineLimit(1).truncationMode(.middle).minimumScaleFactor(0.6)
                    .accessibilityLabel(w.key.map { "\(letters[$0]): \(w.title)" } ?? w.title)
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    if w.isProblem { Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 12 * z)).foregroundStyle(Color.ink) }
                    ViewThatFits(in: .horizontal) {
                        Text(w.line).lineLimit(1).fixedSize()
                        if let short = w.short { Text(short).lineLimit(1).fixedSize() }
                        // Better one whole fact than half of two.
                        if w.key != nil, let icon = w.icon { Text(icon.name).lineLimit(1).fixedSize() }
                        Text(w.short ?? w.line).lineLimit(1).truncationMode(.tail)
                    }
                    .font(.system(size: 14 * z)).foregroundStyle(w.isProblem ? Color.ink : .inkSoft)
                    // What can be done with it, and the shortcut that does it, while it is still under your finger.
                    if let k = w.key, bench.isShownByHand {
                        HStack(alignment: .firstTextBaseline, spacing: 14) {
                            Button { bench.swap(k) } label: { HStack(alignment: .firstTextBaseline, spacing: 5) { Text("Swap").underline(true, color: .inkSoft.opacity(0.5)); Legend(text: "⇧ \(letters[k])") } }
                                .help("Swap this sound for another like it")
                            Button { bench.toggleKept(k) } label: { HStack(alignment: .firstTextBaseline, spacing: 5) { Text(bench.kit.kept.contains(k) ? "Release" : "Keep").underline(true, color: .inkSoft.opacity(0.5)); Legend(text: "⌥ \(letters[k])") } }
                                .help(bench.kit.kept.contains(k) ? "Let this sound go with the others again" : "Keep this sound when you ask for new ones")
                        }
                        .buttonStyle(LineButtonStyle()).fixedSize().padding(.leading, 10)
                    }
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 20)
            Whereabouts(bench: bench, letters: letters)
        }
    }
}

/// How many sounds, from where, and the way into the catalogue.
private struct Whereabouts: View {
    @Bindable var bench: Bench
    var letters: [String]
    @Environment(\.enlarge) private var z
    var body: some View {
        // The second line shares its baseline with the one on the left.
        VStack(alignment: .trailing, spacing: 5 * z) {
            if bench.library.phase == .looking {
                Text("\(bench.library.count.formatted()) sounds").font(.stamped(20 * z)).monospacedDigit().foregroundStyle(Color.ink).padding(.top, 4.5)
            } else if bench.isReady {
                Button { bench.isCatalogueOpen.toggle() } label: {
                    HStack(spacing: 8) {
                        Text("Catalogue")
                        Image(systemName: "sidebar.trailing").font(.system(size: 14 * z, weight: .medium))
                    }
                }
                .buttonStyle(PlateButtonStyle())
                .help(bench.isCatalogueOpen ? "Close the catalogue" : "Open the catalogue of every sound found")
                .accessibilityLabel(bench.isCatalogueOpen ? "Close catalogue" : "Open catalogue")
                .accessibilityValue(bench.scope.map { "Using only \($0.name)" } ?? "\(bench.library.count) sounds")
                .padding(.trailing, -13 * z)
                if let row = bench.pointedRow {
                    Text(bench.groove.isMuted(row) ? "Click to hear \(row.name.lowercased()) again" : "Click to mute \(row.name.lowercased())").font(.system(size: 14 * z)).foregroundStyle(Color.inkSoft)
                } else if let k = bench.pointed, bench.held == nil {
                    Text(bench.isPointingAtRoom ? "Click for a peg that plays key \(letters[k])" : "This peg plays key \(letters[k]). Click to take it out.").font(.system(size: 14 * z)).foregroundStyle(Color.inkSoft)
                } else if let scopeLine {
                    HStack(spacing: 10 * z) {
                        Text(scopeLine).font(.system(size: 14 * z)).foregroundStyle(Color.inkSoft)
                        Button { bench.use(only: nil) } label: { Text("Use everything again").underline(true, color: .inkSoft.opacity(0.5)) }.buttonStyle(LineButtonStyle())
                    }.transition(.inTurn)
                } else if let line = newcomerLine {
                    Button { bench.tryNewcomers() } label: { Text(line).underline(true, color: .inkSoft.opacity(0.5)) }.buttonStyle(LineButtonStyle()).help("Put the new sounds on the keys that suit them").transition(.inTurn)
                } else if let hint = bench.hint, bench.held == nil {
                    Text(hint).font(.system(size: 14 * z)).foregroundStyle(Color.inkSoft).id(hint)
                        .transition(.inTurn)
                }
            }
        }
        .fixedSize()
        .animation(Comfort.isCalm ? nil : .easeOut(duration: 0.35), value: bench.hint)
    }
    /// Kept sounds from elsewhere stay on the bench, and the label must not deny it.
    private var scopeLine: String? {
        guard let s = bench.scope else { return nil }
        let others = (0..<keyCount).filter { k in bench.kit.parts[k].map { !bench.library.holds(s, $0) } ?? false }, areKept = others.allSatisfy(bench.kit.kept.contains)
        return others.isEmpty ? "Only \(s.name)" : "\(s.name) and \(others.count) \(areKept ? "kept" : others.count == 1 ? "other" : "others")"
    }
    private var newcomerLine: String? {
        let n = bench.offer
        guard let first = n.first else { return nil }
        let places = Set(n.map(\.source)).count
        return "Try \(n.count) new \(n.count == 1 ? "sound" : "sounds") from \(places == 1 ? first.source.name : "\(places) places")"
    }
}

private extension AnyTransition {
    /// One line leaves before the next one comes, or both would be unreadable.
    static var inTurn: AnyTransition {
        .asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.3).delay(0.14)), removal: .opacity.animation(.easeOut(duration: 0.12)))
    }
}

struct LineButtonStyle: ButtonStyle {
    @Environment(\.enlarge) private var z
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 14 * z)).foregroundStyle(Color.inkSoft)
            .opacity(configuration.isPressed ? 0.6 : 1).contentShape(Rectangle())
    }
}

private struct Controls: View {
    var bench: Bench
    @Environment(\.enlarge) private var z
    var body: some View {
        // Shortcut legends are the first thing to go when room is short.
        ViewThatFits(in: .horizontal) {
            ControlRow(bench: bench, compact: false)
            ControlRow(bench: bench, compact: true)
            ControlRow(bench: bench, compact: true, tight: true)
            ControlRow(bench: bench, compact: true, tight: true, bare: true)
            // A small display with the catalogue open: smaller words, never cut ones.
            ControlRow(bench: bench, compact: true, tight: true, bare: true).environment(\.enlarge, z * 0.87)
            ControlRow(bench: bench, compact: true, tight: true, bare: true).environment(\.enlarge, z * 0.76)
        }
        .disabled(!bench.isReady)
        // Only the fade is animated; the words inside change at once.
        .animation(.easeOut(duration: 0.3)) { $0.opacity(bench.isReady ? 1 : 0) }
    }
}

private struct ControlRow: View {
    @Bindable var bench: Bench
    var compact: Bool
    var tight = false
    /// Save is only its icon.
    var bare = false
    @Environment(\.enlarge) private var z
    private func recordLabel(_ word: String) -> some View {
        HStack(spacing: 9) {
            Image(systemName: bench.isRecording ? "record.circle.fill" : "record.circle").font(.system(size: 15 * z, weight: .medium))
            Text(word)
            if !compact { Legend(text: "⌘R", inverted: bench.isRecording, on: .onRecord) }
        }
        .fixedSize()
    }

    var body: some View {
        HStack(spacing: tight ? 0 : 4) {
            Button { bench.toggleRunning() } label: {
                HStack(spacing: 9) { Text(bench.isRunning ? "Stop" : "Start").frame(minWidth: 40 * z); if !tight { Legend(text: "space", inverted: true) } }
            }
            .buttonStyle(PlateButtonStyle(filled: true)).padding(.trailing, 6)
            Button { bench.newParts() } label: { HStack(spacing: 9) { Text("New sounds"); if !compact { Legend(text: "return") } } }
                .buttonStyle(PlateButtonStyle()).help("Change every sound you have not kept")
            Button { bench.newGroove() } label: { HStack(spacing: 9) { Text("New groove"); if !compact { Legend(text: "⇧ return") } } }
                .buttonStyle(PlateButtonStyle()).help("Keep the sounds, change what they play")
            Button { bench.toggleRecording() } label: {
                recordLabel("Record")   // the same word, lit: nothing beside it moves
            }
            .buttonStyle(PlateButtonStyle(filled: bench.isRecording, tint: bench.isRecording ? .record : .ink, on: .onRecord))
            .help("Write what you play into the grid").accessibilityLabel(bench.isRecording ? "Recording" : "Record").accessibilityAddTraits(bench.isRecording ? .isSelected : [])
            PlateMenu(help: "Save, send or export") {
                Button("Save Work Order…") { Panels.save(bench) }
                Button("Send to a Friend…") { Panels.share(bench) }
                Divider()
                Button("Export Audio…") { Panels.export(bench) }.disabled(!bench.groove.isAudible)
            } label: { 
                HStack(spacing: 7) {
                    Image(systemName: "square.and.arrow.down").font(.system(size: 15 * z, weight: .medium))
                    if !bare { Text("Save").font(.stamped(16 * z)) }
                }
                .padding(.horizontal, 10 * z).frame(height: 36 * z)
            }
            Spacer(minLength: 4)
            PlateMenu(help: "Choose a kind of groove", spoken: "Groove: \(bench.groove.name)") {
                ForEach(Groove.styleNames, id: \.self) { n in Button(n) { bench.newGroove(style: n) } }
            } label: { Dial(text: bench.groove.name, label: "Groove", isMenu: true) }
            DragNumber(label: "Tempo", text: "\(Int(bench.groove.tempo))", help: "Drag up or down, or use the up and down arrow keys",
                       value: bench.groove.tempo, perPoint: 0.4, step: 1, range: Groove.tempoRange, set: bench.setTempo)
            DragNumber(label: "Swing", text: "\(Int((bench.groove.swing * 100).rounded()))%", help: "Drag up or down, or use the left and right arrow keys",
                       value: bench.groove.swing, perPoint: 0.006, step: 0.05, range: 0...1, set: bench.setSwing).padding(.trailing, -8)
        }
        .lineLimit(1)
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
                    .overlay { Image(systemName: Plain.glyph(for: source)).font(.system(size: size * 0.36, weight: .medium)).foregroundStyle(Color.bed) }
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
