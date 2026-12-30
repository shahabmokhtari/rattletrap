import SwiftUI
import UniformTypeIdentifiers
import Workshop

extension UTType { static let workOrder = UTType(exportedAs: "com.percussivemaintenance.workorder", conformingTo: .json) }

@main @MainActor enum PercussiveMaintenanceApp {
    private static let delegate = AppDelegate()
    static func main() {
        let app = NSApplication.shared
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        app.run()
    }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let bench: Bench
    private var window: NSWindow?
    private var notes: NSWindow?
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

    func applicationWillFinishLaunching(_ n: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        NSApp.mainMenu = MainMenu.make(bench: bench, notes: { [weak self] in self?.showNotes() })
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        // Unit tests drive their own bench.
        guard NSClassFromString("XCTestCase") == nil else { return }
        let w = Self.plate(BenchView(bench: bench), title: "Percussive Maintenance", id: "bench", style: [.miniaturizable, .resizable])
        w.contentMinSize = NSSize(width: 820, height: 560)
        w.collectionBehavior.insert(.fullScreenPrimary)
        w.delegate = self
        w.setContentSize(NSSize(width: 1180, height: 800))
        w.center()
        #if !HARNESS
        w.setFrameAutosaveName("bench")
        #endif
        w.makeKeyAndOrderFront(nil)
        window = w
        NSApp.activate()
        Task {
            await bench.open {
                isOpen = true
                bench.take(pending, at: nil)
                pending = []
            }
        }
        #if HARNESS
        Harness.start(bench)
        #endif
    }

    /// A window that is painted enamel from edge to edge.
    private static func plate(_ view: some View, title: String, id: String, style: NSWindow.StyleMask) -> NSWindow {
        let w = NSWindow(contentRect: .zero, styleMask: style.union([.titled, .closable, .fullSizeContentView]), backing: .buffered, defer: false)
        w.title = title
        w.identifier = .init(id)
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
        w.isReleasedWhenClosed = false
        w.isRestorable = false
        w.backgroundColor = NSColor(Color.bed)
        // A controller, not a bare hosting view: with the latter the Metal layer never reaches the screen.
        let host = NSHostingController(rootView: view)
        host.sizingOptions = []   // the window decides its size
        w.contentViewController = host
        return w
    }

    private static func roomForNotes(_ screen: NSScreen?) -> CGFloat {
        #if HARNESS
        if let h = ProcessInfo.processInfo.environment["PM_ROOM"].flatMap(Double.init) { return h }
        #endif
        return (screen?.visibleFrame.height ?? 800) - 40
    }
    private func showNotes() {
        if notes?.isVisible != true {
            let sheet = ServiceNotes(example: bench.example), size = NSHostingView(rootView: sheet).fittingSize
            let w = Self.plate(ScrollView { sheet }.scrollBounceBehavior(.basedOnSize).ignoresSafeArea(), title: "Service Notes", id: "notes", style: [])
            w.isMovableByWindowBackground = true
            // On a small display the sheet scrolls.
            w.setContentSize(NSSize(width: size.width, height: min(size.height, Self.roomForNotes((window?.screen ?? .main)))))
            if let old = notes { w.setFrameOrigin(old.frame.origin) } else { w.center() }
            notes = w
        }
        notes?.makeKeyAndOrderFront(nil)
    }

    func application(_ app: NSApplication, open urls: [URL]) {
        if isOpen { bench.take(urls, at: nil) } else { pending += urls }
        window?.makeKeyAndOrderFront(nil)
    }

    /// The bench is the app. Closing it stops the machine.
    func windowWillEnterFullScreen(_ n: Notification) { if let window { Drawer.entersFullScreen(window) } }
    func windowDidExitFullScreen(_ n: Notification) { Drawer.leftFullScreen() }
    func windowWillClose(_ n: Notification) { NSApp.terminate(nil) }
    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ n: Notification) {
        bench.rememberNow()
        guard let window else { return }
        #if HARNESS
        Harness.log("closing frame \(Drawer.frame(of: window))")
        #else
        let frame = Drawer.frame(of: window)
        window.setFrameAutosaveName("")   // so that nothing writes over it on the way out
        UserDefaults.standard.set(frame, forKey: "NSWindow Frame bench")
        #endif
    }
}

/// Everything the keyboard does, on one sheet.
struct ServiceNotes: View {
    /// One of this Mac's own sounds, to show what a disc means.
    var example: Bench.Example?

    private let keys: [([String], String)] = [
        (["Q", "W", "E"], "Hit the sound on that key"),
        (["space"], "Start or stop the groove"),
        (["return"], "New sounds, except the ones you keep"),
        (["⇧", "return"], "New groove, same sounds"),
        (["⇧", "Q"], "Swap the sound on Q for another like it"),
        (["⌥", "Q"], "Keep the sound on Q, or release it"),
        (["⌘", "R"], "Record what you play into the groove"),
        (["↑", "↓"], "Tempo, by ten with Shift"),
        (["←", "→"], "Swing"),
        (["tab"], "Go to the grid and put pegs in with the keys"),
        (["⌘", "F"], "Find a sound by name, app or what it sounds like"),
        (["⌘", "Z"], "Take back anything, new sounds too"),
        (["esc"], "Silence, or put a sound back"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(alignment: .top, spacing: 26) {
                if let example { Specimen(example: example) }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Service notes").font(.stamped(30))
                    Text("Every disc is a sound that was already on this Mac, inside an app or the system. Its outline is the sound: one turn is one play, and the further out the edge, the louder it is. Punch marks number its copies within a row.")
                        .font(.system(size: 14)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                }
            }
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 7) {
                ForEach(keys, id: \.1) { k in
                    GridRow {
                        HStack(spacing: 4) { ForEach(k.0, id: \.self) { Keycap(text: $0) } }.gridColumnAlignment(.trailing)
                        Text(k.1).font(.system(size: 14))
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Drop an app on the window to play nothing but that app and what you keep.")
                Text("In the grid, a new peg plays the sound you last hit in its row, and a small peg is a soft hit. Click a row’s name to mute it.")
                Text("Save exports audio, keeps your groove as a work order or sends that to a friend. A work order holds no audio: their Mac rebuilds it from its nearest sounds.")
                Text("Apart from what you send yourself, nothing leaves this Mac, and no app is ever changed. The sounds belong to their makers: check before you publish what you export.")
            }
            .font(.system(size: 14)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Color.ink)
        .padding(.horizontal, 32).padding(.top, 36).padding(.bottom, 32).frame(width: 580, alignment: .leading)
        .background(Color.bed.ignoresSafeArea())
    }

    private struct Keycap: View {
        var text: String
        var body: some View {
            Text(text).font(.stamped(13)).padding(.horizontal, 7).frame(minWidth: 26, minHeight: 24)
                .overlay { RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color.ink.opacity(0.55), lineWidth: 1) }
        }
    }

    /// A disc with its beginning marked.
    private struct Specimen: View {
        var example: Bench.Example
        var body: some View {
            VStack(spacing: 5) {
                Text("Starts here").font(.system(size: 11)).foregroundStyle(Color.inkSoft)
                Disc(cam: example.cam, metal: Disc.color(example.family)).frame(width: 108, height: 108)
                    .overlay(alignment: .top) {
                        // From the words down to the edge they are about.
                        let y = Disc.start(of: example.cam, in: 108)
                        Rectangle().fill(Color.ink).frame(width: 1, height: y + 3).offset(y: -5)
                    }
                Text(example.name).font(.system(size: 11)).foregroundStyle(Color.inkSoft).lineLimit(2).multilineTextAlignment(.center)
                    .padding(.top, -Disc.room(below: example.cam, in: 108))   // as close to a small disc as to a large one
            }
            .frame(width: 124)
            .accessibilityElement(children: .ignore).accessibilityLabel("The disc of \(example.name), a sound from this Mac")
        }
    }
}
