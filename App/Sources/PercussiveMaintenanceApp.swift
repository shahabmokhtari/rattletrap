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
            await bench.open()
            isOpen = true
            for u in pending { bench.take([u], at: nil) }
            pending = []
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

    private func showNotes() {
        if notes == nil {
            let w = Self.plate(ServiceNotes(), title: "Service Notes", id: "notes", style: [])
            w.isMovableByWindowBackground = true
            w.setContentSize(NSHostingView(rootView: ServiceNotes()).fittingSize)
            w.center()
            notes = w
        }
        notes?.makeKeyAndOrderFront(nil)
    }

    func application(_ app: NSApplication, open urls: [URL]) {
        if isOpen { bench.take(urls, at: nil) } else { pending += urls }
        window?.makeKeyAndOrderFront(nil)
    }

    /// The bench is the app. Closing it stops the machine.
    func windowWillClose(_ n: Notification) { NSApp.terminate(nil) }
    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ n: Notification) { bench.rememberNow() }
}

/// Everything the keyboard does, on one sheet.
struct ServiceNotes: View {
    private let keys: [(String, String)] = [
        ("Any letter or number", "Hit that sound"),
        ("Space", "Start or stop the machine"),
        ("Return", "New sounds, except the ones you keep"),
        ("Shift Return", "New groove, same sounds"),
        ("Shift and a key", "Swap that sound for another like it"),
        ("Option and a key", "Keep that sound, or release it"),
        ("Up, Down", "Tempo. With Shift, by ten"),
        ("Left, Right", "Swing"),
        ("Tab", "Go to the rail and type pegs into it"),
        ("Escape", "Silence"),
    ]
    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Service notes").font(.stamped(30))
                Text("Every disc is a sound that was already on this Mac, inside an app or the system. Its outline is the sound: one turn from the top is one play, and the edge is how loud it is.")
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
        .padding(.horizontal, 32).padding(.top, 16).padding(.bottom, 32).frame(width: 540, alignment: .leading)
        .background(Color.bed.ignoresSafeArea())
    }
}
