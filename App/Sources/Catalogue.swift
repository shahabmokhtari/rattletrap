import SwiftUI
import Workshop

/// Every sound found, by the app it was hiding in.
struct Catalogue: View {
    @Bindable var bench: Bench
    @State private var query = ""
    @State private var selection: String?
    @State private var open: Set<String> = []
    @FocusState private var isSearching: Bool

    private var hits: [Part] {
        let words = query.lowercased().split(separator: " ")
        guard !words.isEmpty else { return [] }
        let verdicts = bench.library.verdicts
        return bench.library.shelves.lazy.flatMap(\.parts).filter { p in
            let text = "\(p.name) \(p.source.name) \(verdicts[p.path]?.resembles.joined(separator: " ") ?? "")".lowercased()
            return words.allSatisfy { text.contains($0) }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").foregroundStyle(Color.inkSoft)
                TextField("Name, app or what it sounds like", text: $query).textFieldStyle(.plain).focused($isSearching)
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
            if query.isEmpty { shelves } else if found.isEmpty { nothing } else { results(found) }

            Text(bench.held == nil ? "Pick a sound to hear all of it." : "Now press the key it should live on.")
                .font(.system(size: 12)).foregroundStyle(Color.inkSoft)
                .padding(.horizontal, 16).padding(.vertical, 12)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color.drawer)
        .overlay(alignment: .leading) { Rectangle().fill(.black.opacity(0.18)).frame(width: 1) }
        .onAppear { isSearching = true }
        .onDisappear { bench.held = nil }
        .onChange(of: selection) { _, id in pick(id) }
        .onChange(of: bench.held) { _, h in if h == nil { selection = nil } }
    }

    private func close() { bench.isCatalogueOpen = false }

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
        .listStyle(.sidebar).scrollContentBackground(.hidden)
    }

    private func results(_ parts: [Part]) -> some View {
        List(parts, selection: $selection) { row($0, showsSource: true) }.listStyle(.sidebar).scrollContentBackground(.hidden)
    }

    private var nothing: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Nothing by that name").font(.stamped(18)).foregroundStyle(Color.ink)
            Text("Try an app, or a word like bell, water or drum.").font(.system(size: 13)).foregroundStyle(Color.inkSoft)
        }
        .padding(16).frame(maxHeight: .infinity, alignment: .top)
    }

    private func row(_ p: Part, showsSource: Bool) -> some View {
        HStack(spacing: 8) {
            if showsSource { Image(nsImage: IconCache.icon(p.source.path)).resizable().frame(width: 18, height: 18).accessibilityHidden(true) }
            Text(p.name).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 6)
            Text(p.features.duration < 0.995 ? "\(Int(p.features.duration * 1000)) ms" : String(format: "%.1f s", p.features.duration))
                .font(.system(size: 11)).monospacedDigit().foregroundStyle(.secondary)
        }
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
            Image(nsImage: IconCache.icon(shelf.source.path)).resizable().frame(width: 22, height: 22).accessibilityHidden(true)
            Text(shelf.source.name).fontWeight(active ? .semibold : .regular).lineLimit(1)
            Spacer(minLength: 4)
            if isOver || active {
                Button(active ? "In use" : "Play only this") { bench.use(only: active ? nil : shelf.source) }
                    .buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.ink)
                    .help(active ? "Go back to everything" : "Build all forty parts from \(shelf.source.name)")
            }
            Text("\(shelf.parts.count)").font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary)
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
