import SwiftUI
import Workshop

/// Every sound found, by the app it was hiding in.
struct Catalogue: View {
    @Bindable var bench: Bench
    @State private var query = ""
    @State private var selection: String?
    /// How often the picked sound was asked for again.
    @State private var again = 0
    @State private var clicks: Any?
    @State private var open: Set<String> = []
    @FocusState private var isSearching: Bool
    @FocusState private var isListing: Bool

    @State private var finder = Finder()
    private var hits: [Part] { finder.hits(query, in: bench.library) }

    /// Searches thousands of names between two key presses, and never twice for the same question.
    @MainActor final class Finder {
        private struct Line { var part: Part; var name: String; var all: String }
        private var lines: [Line] = [], edition = -1, asked = "", heard = -1, answer: [Part] = []
        private var labels: [String: String] = [:]

        func hits(_ query: String, in library: Library) -> [Part] {
            let words = query.lowercased().split(separator: " ").map(String.init), verdicts = library.verdicts, shelves = library.shelves
            guard !words.isEmpty else { return [] }
            if edition != library.edition {
                // A sound in a dropped folder can be on two shelves. It is one row, found by either name.
                var apps: [String: String] = [:], seen = Set<String>()
                for s in shelves { let app = " " + s.source.name.lowercased(); for p in s.parts { apps[p.path, default: ""] += app } }
                lines = shelves.flatMap { s in
                    s.parts.filter { seen.insert($0.path).inserted }.map { p in let n = "\(p.title) \(p.name)".lowercased(); return Line(part: p, name: n, all: n + apps[p.path]!) }
                }
                edition = library.edition; heard = -1
            }
            let q = words.joined(separator: " ")
            if q == asked, heard == verdicts.count { return answer }
            #if HARNESS
            let began = AudioEngine.now
            defer { Harness.log("search \(q) took \(String(format: "%.1f", (AudioEngine.now - began) * 1000)) ms for \(lines.count)") }
            #endif
            // Whoever types all of an app's name wants that app. Then names, then apps, then what the sound resembles.
            var ranked: [[Part]] = [[], [], [], []]
            for l in lines {
                if l.part.source.name.lowercased() == q { ranked[0].append(l.part) } else if words.allSatisfy({ l.name.contains($0) }) { ranked[1].append(l.part) } else if words.allSatisfy({ l.all.contains($0) }) { ranked[2].append(l.part) } else if let r = verdicts[l.part.path]?.resembles, !r.isEmpty {
                    let likeness = r.map(spoken)
                    if words.allSatisfy({ w in l.all.contains(w) || likeness.contains { $0.contains(w) } }) { ranked[3].append(l.part) }
                }
            }
            let found = ranked.flatMap { $0 }
            if q == asked, !answer.isEmpty {
                // Somebody is reading this. What turns up late goes to the end, so that nothing moves under the pointer.
                let there = Dictionary(found.map { ($0.path, $0) }, uniquingKeysWith: { a, _ in a }), shown = Set(answer.map(\.path))
                answer = answer.compactMap { there[$0.path] } + found.filter { !shown.contains($0.path) }
            } else { answer = found }
            asked = q; heard = verdicts.count
            return answer
        }
        private func spoken(_ label: String) -> String {
            if let s = labels[label] { return s }
            let s = Plain.searchable(label); labels[label] = s
            return s
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").foregroundStyle(Color.inkSoft)
                TextField("", text: $query, prompt: Text("Name, app or what it sounds like").foregroundStyle(Color.inkSoft)).accessibilityLabel("Search sounds").textFieldStyle(.plain).focused($isSearching)
                    .onKeyPress(.downArrow) { moveToList() }
                    .onSubmit { _ = moveToList() }
                    .onExitCommand { if query.isEmpty { close() } else { query = "" } }
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain).foregroundStyle(Color.inkSoft).accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 10).frame(height: 32)
            .background { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.bed) }
            .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.ink.opacity(isSearching ? 0.55 : 0.16)) }
            .padding(.horizontal, 14).padding(.top, 16).padding(.bottom, 8)

            let found = hits
            if query.allSatisfy(\.isWhitespace) { shelves } else if found.isEmpty { nothing } else { results(found) }

            Text(bench.library.isListening && !query.allSatisfy(\.isWhitespace) ? "Still sorting \(max(1, bench.library.unheard).formatted()) sounds by what they sound like. More may turn up."
                 : "Open a source and pick a sound to hear it, then press the key it should live on. Drop an app on the window to use only its sounds and the ones you keep.")
                .font(.system(size: 12)).lineSpacing(2).foregroundStyle(Color.inkSoft).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16).padding(.vertical, 12)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color.drawer)
        .overlay(alignment: .leading) { Rectangle().fill(.black.opacity(0.18)).frame(width: 1) }
        .dropDestination(for: URL.self) { urls, _ in
            // A row let go over its own list was not brought here.
            let known = Set(bench.library.parts.map(\.path)), new = urls.filter { !known.contains($0.path) }
            bench.take(new, at: nil); return !new.isEmpty
        }
        .onAppear {
            isSearching = true
            // The list only speaks up when another row is picked. A second click asks to hear this one again.
            clicks = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { e in
                MainActor.assumeIsolated { if Self.isOnPickedRow(e), let held = bench.held { again += 1; bench.audition(held) } }
                return e
            }
        }
        .onChange(of: bench.searches) { isSearching = true }
        .onDisappear { bench.held = nil; bench.isTyping = false; if let clicks { NSEvent.removeMonitor(clicks) }; clicks = nil }
        // Back in the search field, keys are letters again, so nothing may still be waiting for one.
        .onChange(of: isSearching) { _, on in bench.isTyping = on; if on { bench.held = nil } }
        .onChange(of: selection) { _, id in pick(id) }
        .onChange(of: query) { bench.typedAt = .now }
        .onChange(of: bench.held) { _, h in if h == nil { DispatchQueue.main.async { if bench.held == nil { selection = nil } } } }
    }

    /// From the search field into what it found.
    private func moveToList() -> KeyPress.Result {
        guard let first = hits.first else { return .ignored }
        isSearching = false; isListing = true
        // Not in the same breath: the table objects to being changed while it is taking the focus.
        DispatchQueue.main.async { selection = first.id }
        return .handled
    }

    private func close() { bench.isCatalogueOpen = false }

    private static func isOnPickedRow(_ e: NSEvent) -> Bool {
        var v = e.window?.contentView.flatMap { $0.hitTest($0.superview?.convert(e.locationInWindow, from: nil) ?? e.locationInWindow) }
        while let w = v, !(w is NSTableView) { v = w.superview }
        guard let table = v as? NSTableView, table.selectedRow >= 0 else { return false }
        return table.row(at: table.convert(e.locationInWindow, from: nil)) == table.selectedRow
    }

    private func pick(_ id: String?) {
        guard let id, let part = bench.library.parts.first(where: { $0.path == id }) else { return }
        bench.held = part
        bench.audition(part)
    }

    private var shelves: some View {
        List(selection: $selection) {
            ForEach(bench.library.shelves) { shelf in
                DisclosureGroup(isExpanded: Binding(get: { open.contains(shelf.id) }, set: { if $0 { open.insert(shelf.id) } else { open.remove(shelf.id) } })) {
                    ForEach(shelf.parts) { row($0, showsSource: false).tag($0.path) }
                } label: { ShelfRow(bench: bench, shelf: shelf) { if !open.insert(shelf.id).inserted { open.remove(shelf.id) } } }
            }
        }
        .listStyle(.sidebar).scrollContentBackground(.hidden).mask { Self.fade }
    }

    /// Rows sink away at the bottom, so that a half one never looks like a mistake.
    private static var fade: some View {
        VStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 40); Color.clear.frame(height: 16) }
    }

    private func results(_ parts: [Part]) -> some View {
        List(parts, selection: $selection) { row($0, showsSource: true) }.focused($isListing).listStyle(.sidebar).scrollContentBackground(.hidden).mask { Self.fade }
    }

    static func length(_ s: Double) -> String {
        s < 0.995 ? "\(max(1, Int(s * 1000))) ms" : s < 9.95 ? String(format: "%.1f s", s) : String(format: "%d:%02d", Int(s.rounded()) / 60, Int(s.rounded()) % 60)
    }

    private var nothing: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Nothing by that name").font(.stamped(18)).foregroundStyle(Color.ink)
            Text("Try an app, or a word like bell, water or drum.").font(.system(size: 13)).foregroundStyle(Color.inkSoft)
        }
        .padding(16).frame(maxHeight: .infinity, alignment: .top)
    }

    /// Why a sound turned up, when its name does not say.
    private func reason(_ p: Part) -> String? {
        let words = query.lowercased().split(separator: " ")
        guard !words.isEmpty, let r = bench.library.verdicts[p.path]?.resembles else { return nil }
        let app = "\(p.name) \(p.source.name)".lowercased()
        guard !words.allSatisfy({ app.contains($0) }), let hit = r.first(where: { l in words.contains { Plain.searchable(l).contains($0) } }) else { return nil }
        // The word that was looked for comes first, where it cannot be cut off. What it sounds like most
        // is there too, since that is what the bench says.
        let asked = Plain.words(hit), most = Plain.words(r[0])
        return "\(p.source.name), like \(asked)\(most == asked ? "" : " or \(most)")"
    }

    private func row(_ p: Part, showsSource: Bool) -> some View {
        let isPicked = selection == p.path, soft = isPicked ? Color.bed.opacity(0.85) : .inkSoft
        return HStack(spacing: 8) {
            SoundDisc(part: p, size: 26, turns: isPicked ? 1 + again : 0, isInverted: isPicked)
            VStack(alignment: .leading, spacing: 1) {
                Text(p.title).foregroundStyle(isPicked ? Color.bed : .ink).lineLimit(1).truncationMode(.middle)
                if showsSource { Text(reason(p) ?? p.source.name).font(.system(size: 11)).foregroundStyle(soft).lineLimit(1) }
            }
            Spacer(minLength: 6)
            Text(Self.length(p.seconds))
                .font(.system(size: 11)).monospacedDigit().foregroundStyle(soft)
        }
        .listRowBackground(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(isPicked ? Color.ink : .clear).padding(.horizontal, 10))
        .help(p.fileName)
        .draggable(URL(fileURLWithPath: p.path))
        .contextMenu {
            Button("Use Only \(p.source.name)") { bench.use(only: p.source) }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: p.path)]) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint("Plays the sound and holds it. Then press a key to place it.")
    }
}

private struct ShelfRow: View {
    @Bindable var bench: Bench
    var shelf: Library.Shelf
    var toggle: () -> Void
    @State private var isOver = false
    var body: some View {
        let active = bench.scope == shelf.source
        HStack(spacing: 8) {
            SourceIcon(source: shelf.source, size: 22)
            Text(shelf.source.name).foregroundStyle(Color.ink).fontWeight(active ? .semibold : .regular).lineLimit(1)
            Spacer(minLength: 4)
            if isOver || active {
                Button(active ? "In use" : "Play only this") { bench.use(only: active ? nil : shelf.source) }
                    .buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.ink)
                    .help(active ? "Go back to everything" : "Fill the bench with sounds from \(shelf.source.name)")
            }
            Text("\(shelf.parts.count)").font(.system(size: 12)).monospacedDigit().foregroundStyle(Color.inkSoft)
        }
        .frame(height: 28).contentShape(Rectangle())
        .onTapGesture(perform: toggle)
        .onHover { isOver = $0 }
        .contextMenu {
            Button("Play Only \(shelf.source.name)") { bench.use(only: shelf.source) }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: shelf.source.path)]) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(shelf.source.name), \(shelf.parts.count) sounds")
        .accessibilityAction(named: "Play only this") { bench.use(only: shelf.source) }
        .accessibilityAction { toggle() }
    }
}
