import SwiftUI
import UniformTypeIdentifiers
import Workshop

extension UTType { static let workOrder = UTType(exportedAs: "com.percussivemaintenance.workorder", conformingTo: .json) }

@main
struct PercussiveMaintenanceApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        Window("Percussive Maintenance", id: "bench") {
            BenchView(bench: delegate.bench)
                .frame(minWidth: 820, minHeight: 560)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1180, height: 800)
        .commands { BenchCommands(bench: delegate.bench) }

        Window("Service Notes", id: "notes") { ServiceNotes() }
            .windowResizability(.contentSize)
            .defaultLaunchBehavior(.suppressed)
            .restorationBehavior(.disabled)
            .commandsRemoved()
    }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    let bench: Bench
    private var pending: [URL] = []
    private var isOpen = false

    override init() {
        #if HARNESS
        bench = Harness.makeBench()
        #else
        bench = Bench()
        #endif
        super.init()
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        // Unit tests drive their own bench.
        guard NSClassFromString("XCTestCase") == nil else { return }
        Task {
            await bench.open()
            isOpen = true
            for u in pending { bench.take([u], at: nil) }
            pending = []
        }
        #if HARNESS
        Harness.start(bench)
        #endif
    }

    func application(_ app: NSApplication, open urls: [URL]) {
        if isOpen { bench.take(urls, at: nil) } else { pending += urls }
        NSApp.windows.first { $0.identifier?.rawValue.contains("bench") ?? false }?.makeKeyAndOrderFront(nil)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ n: Notification) { bench.rememberNow() }
}

struct BenchCommands: Commands {
    @Bindable var bench: Bench
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Open Work Order…") { Panels.open(bench) }.keyboardShortcut("o")
            Menu("Open Recent") {
                // `undoVersion` changes whenever a file is opened, which refreshes this list.
                let _ = bench.undoVersion
                ForEach(NSDocumentController.shared.recentDocumentURLs, id: \.self) { u in Button(u.deletingPathExtension().lastPathComponent) { bench.openWorkOrder(u) } }
                Divider()
                Button("Clear Menu") { NSDocumentController.shared.clearRecentDocuments(nil) }
            }
            Button("Look Inside an App…") { Panels.strip(bench) }.keyboardShortcut("o", modifiers: [.command, .shift])
        }
        CommandGroup(replacing: .saveItem) {
            Button("Save Work Order…") { Panels.save(bench) }.keyboardShortcut("s").disabled(!bench.isReady)
            Button("Share Work Order…") { Panels.share(bench) }.disabled(!bench.isReady)
            Divider()
            Button("Export Audio…") { Panels.export(bench) }.keyboardShortcut("e").disabled(!bench.isReady || bench.groove.isEmpty)
        }
        CommandGroup(replacing: .undoRedo) {
            let _ = bench.undoVersion
            Button(bench.undo.undoMenuItemTitle) { if !text(#selector(UndoManager.undo)) { bench.performUndo() } }.keyboardShortcut("z").disabled(!bench.undo.canUndo && !isTyping)
            Button(bench.undo.redoMenuItemTitle) { if !text(#selector(UndoManager.redo)) { bench.performRedo() } }.keyboardShortcut("z", modifiers: [.command, .shift]).disabled(!bench.undo.canRedo && !isTyping)
        }
        CommandGroup(after: .pasteboard) {
            Divider()
            Button("Find a Sound…") { find() }.keyboardShortcut("f").disabled(!bench.isReady)
        }
        CommandGroup(before: .toolbar) {
            Button(bench.isCatalogueOpen ? "Hide Catalogue" : "Show Catalogue") { bench.isCatalogueOpen.toggle() }.keyboardShortcut("l").disabled(!bench.isReady)
            Divider()
        }
        CommandMenu("Machine") {
            Group {
                Button(bench.isRunning ? "Stop" : "Start") { bench.toggleRunning() }
                Button(bench.isRecording ? "Stop Recording" : "Record") { bench.toggleRecording() }.keyboardShortcut("r")
                Button("Silence") { bench.hush() }.keyboardShortcut(".")
                Divider()
                Button("New Parts") { bench.newParts() }.keyboardShortcut("n")
                Button("New Groove") { bench.newGroove() }.keyboardShortcut("n", modifiers: [.command, .shift])
                Button("Clear Groove") { bench.clearGroove() }.keyboardShortcut(.delete).disabled(bench.groove.isEmpty)
                Divider()
                Button("Faster") { bench.setTempo(bench.groove.tempo + 1) }.keyboardShortcut("+")
                Button("Slower") { bench.setTempo(bench.groove.tempo - 1) }.keyboardShortcut("-")
                Divider()
                Button("Use Everything on This Mac") { bench.use(only: nil) }.disabled(bench.scope == nil)
                Menu("Use Only") {
                    ForEach(bench.library.shelves.prefix(24)) { s in Button("\(s.source.name) (\(s.parts.count))") { bench.use(only: s.source) } }
                }
            }
            .disabled(!bench.isReady)
        }
        CommandGroup(replacing: .help) {
            Button("Service Notes") { openWindow(id: "notes") }.keyboardShortcut("?")
        }
    }

    private var isTyping: Bool { NSApp.keyWindow?.firstResponder is NSText }
    /// Sends undo to a text field when one is being edited.
    private func text(_ s: Selector) -> Bool {
        guard let t = NSApp.keyWindow?.firstResponder as? NSText, let u = t.undoManager else { return false }
        if s == #selector(UndoManager.undo) { if u.canUndo { u.undo() } } else if u.canRedo { u.redo() }
        return true
    }
    private func find() {
        // Reopening puts the caret in the field.
        if bench.isCatalogueOpen { bench.isCatalogueOpen = false; DispatchQueue.main.async { bench.isCatalogueOpen = true } } else { bench.isCatalogueOpen = true }
    }
}

@MainActor enum Panels {
    static func open(_ b: Bench) {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.workOrder]
        p.message = "Choose a work order. Parts this Mac does not have are replaced by the nearest it does."
        p.begin { if $0 == .OK, let u = p.url { b.openWorkOrder(u) } }
    }
    static func strip(_ b: Bench) {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.application, .folder]
        p.canChooseDirectories = true
        p.directoryURL = URL(fileURLWithPath: "/Applications")
        p.prompt = "Look Inside"
        p.message = "Choose an app. If it makes sounds, the whole bench will be built from them."
        p.begin { if $0 == .OK, let u = p.url { b.take([u], at: nil) } }
    }
    static func save(_ b: Bench) {
        let p = NSSavePanel()
        p.allowedContentTypes = [.workOrder]
        p.nameFieldStringValue = b.groove.name
        p.message = "A work order holds the groove and a description of each part, never the audio."
        p.begin { if $0 == .OK, let u = p.url { b.save(to: u) } }
    }
    static func share(_ b: Bench) {
        let u = FileManager.default.temporaryDirectory.appending(path: "\(b.groove.name).workorder")
        guard let d = try? b.workOrder().encoded(), (try? d.write(to: u, options: .atomic)) != nil, let v = NSApp.keyWindow?.contentView else {
            b.say(.problem("The work order could not be prepared for sharing."), for: 6); return
        }
        NSSharingServicePicker(items: [u]).show(relativeTo: NSRect(x: v.bounds.midX, y: v.isFlipped ? 60 : v.bounds.maxY - 60, width: 1, height: 1), of: v, preferredEdge: .minY)
    }
    static func export(_ b: Bench) {
        let p = NSSavePanel(), choice = ExportChoice()
        p.allowedContentTypes = [.wav]
        p.nameFieldStringValue = b.groove.name
        let box = NSHostingView(rootView: ExportOptions(choice: choice, seconds: b.groove.length) { [weak p] in p?.allowedContentTypes = [$0 ? .mpeg4Audio : .wav] })
        box.setFrameSize(box.fittingSize)
        p.accessoryView = box
        p.begin { if $0 == .OK, let u = p.url { b.export(to: u, loops: choice.loops) } }
    }
}

@MainActor @Observable final class ExportChoice { var loops = 4; var compressed = false }

struct ExportOptions: View {
    @Bindable var choice: ExportChoice
    var seconds: Double
    var format: (Bool) -> Void
    var body: some View {
        Form {
            Picker("Length:", selection: $choice.loops) {
                ForEach([1, 2, 4, 8, 16], id: \.self) { n in Text("\(n) \(n == 1 ? "round" : "rounds"), \(Int((seconds * Double(n) + 1.8).rounded())) seconds").tag(n) }
            }
            Picker("Format:", selection: $choice.compressed) { Text("WAV, 24-bit").tag(false); Text("AAC, 256 kbps").tag(true) }
        }
        .fixedSize().padding(16)
        .onChange(of: choice.compressed) { _, c in format(c) }
    }
}

/// Everything the keyboard does, on one sheet.
struct ServiceNotes: View {
    private let keys: [(String, String)] = [
        ("Any letter or number", "Hit that part"),
        ("Space", "Start or stop the machine"),
        ("Return", "New parts, except the ones you keep"),
        ("Shift Return", "New groove, same parts"),
        ("Shift and a key", "Swap that part for another like it"),
        ("Option and a key", "Keep that part, or release it"),
        ("Up, Down", "Tempo. With Shift, by ten"),
        ("Left, Right", "Swing"),
        ("Tab", "Go to the rail and place pegs from the keyboard"),
        ("Escape", "Silence"),
    ]
    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Service notes").font(.stamped(30))
                Text("Every part is a sound that was already on this Mac, inside an app or the system. Its outline is the sound: one turn from the top is one play, and the edge is how loud it is.")
                    .font(.system(size: 14)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
            }
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 20, verticalSpacing: 9) {
                ForEach(keys, id: \.0) { k in GridRow { Text(k.0).font(.stamped(15)); Text(k.1).font(.system(size: 14)).foregroundStyle(Color.inkSoft) } }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Drop an app on the bench to play nothing but that app.")
                Text("Send a work order to a friend. It holds no audio, so their Mac rebuilds it from the nearest sounds it has.")
                Text("Nothing leaves this Mac, and no app is ever changed. The sounds belong to their makers: check before you publish what you export.")
            }
            .font(.system(size: 14)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Color.ink)
        .padding(32).frame(width: 520, alignment: .leading)
        .background(Color.bed)
    }
}
