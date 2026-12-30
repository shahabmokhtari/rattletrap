import AppKit
import Workshop

/// A menu item that carries its own action, and works out its title and state each time it is about to be used.
final class BlockItem: NSMenuItem, NSMenuItemValidation {
    private let run: () -> Void
    private let refresh: (@MainActor (NSMenuItem) -> Bool)?

    init(_ title: String, _ key: String = "", _ mods: NSEvent.ModifierFlags = .command, refresh: (@MainActor (NSMenuItem) -> Bool)? = nil, _ run: @escaping () -> Void) {
        self.run = run
        self.refresh = refresh
        super.init(title: title, action: #selector(go), keyEquivalent: key)
        keyEquivalentModifierMask = key.isEmpty ? [] : mods
        target = self
    }
    @available(*, unavailable) required init(coder: NSCoder) { fatalError("not used") }
    @objc private func go() { run() }
    func validateMenuItem(_ item: NSMenuItem) -> Bool { MainActor.assumeIsolated { refresh?(self) ?? true } }
}

/// A submenu filled in each time it opens.
final class FreshMenu: NSMenu, NSMenuDelegate {
    private let fill: @MainActor () -> [NSMenuItem]
    @MainActor init(_ title: String, _ fill: @escaping @MainActor () -> [NSMenuItem]) {
        self.fill = fill
        super.init(title: title)
        delegate = self
    }
    @available(*, unavailable) required init(coder: NSCoder) { fatalError("not used") }
    func menuNeedsUpdate(_ menu: NSMenu) { items = fill() }
}

@MainActor enum MainMenu {
    static func make(bench: Bench, notes: @escaping () -> Void) -> NSMenu {
        /// A panel that hangs from the window has the word until it is gone.
        func isFree() -> Bool { !NSApp.windows.contains { $0.attachedSheet != nil } }
        func ready(_ also: @escaping @MainActor () -> Bool = { true }) -> @MainActor (NSMenuItem) -> Bool { { _ in bench.isReady && isFree() && also() } }
        func titled(_ title: @escaping @MainActor () -> String) -> @MainActor (NSMenuItem) -> Bool { { $0.title = title(); return bench.isReady && isFree() } }
        func standard(_ title: String, _ action: Selector, _ key: String = "", _ mods: NSEvent.ModifierFlags = .command) -> NSMenuItem {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: key); i.keyEquivalentModifierMask = mods; return i
        }
        func sub(_ menu: NSMenu) -> NSMenuItem { let i = NSMenuItem(title: menu.title, action: nil, keyEquivalent: ""); i.submenu = menu; return i }
        func menu(_ title: String, _ items: [NSMenuItem]) -> NSMenu { let m = NSMenu(title: title); m.items = items; return m }
        let line = { NSMenuItem.separator() }
        let name = "Percussive Maintenance"

        let services = NSMenu(title: "Services")
        let app = menu(name, [
            standard("About \(name)", #selector(NSApplication.orderFrontStandardAboutPanel(_:))), line(),
            sub(services), line(),
            standard("Hide \(name)", #selector(NSApplication.hide(_:)), "h"),
            standard("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]),
            standard("Show All", #selector(NSApplication.unhideAllApplications(_:))), line(),
            standard("Quit \(name)", #selector(NSApplication.terminate(_:)), "q"),
        ])

        let file = menu("File", [
            BlockItem("Open Work Order…", "o", refresh: { _ in isFree() }) { Panels.open(bench) },
            sub(FreshMenu("Open Recent") {
                let recent = NSDocumentController.shared.recentDocumentURLs
                return recent.map { u in BlockItem(u.deletingPathExtension().lastPathComponent, refresh: { _ in isFree() }) { bench.openWorkOrder(u) } }
                    + (recent.isEmpty ? [] : [line()])
                    + [BlockItem("Clear Menu", refresh: { _ in !recent.isEmpty }) { NSDocumentController.shared.clearRecentDocuments(nil) }]
            }),
            BlockItem("Look Inside an App…", "O", .command, refresh: { _ in isFree() }) { Panels.strip(bench) }, line(),
            standard("Close", #selector(NSWindow.performClose(_:)), "w"),
            BlockItem("Save Work Order…", "s", refresh: ready()) { Panels.save(bench) },
            BlockItem("Send to a Friend…", refresh: ready()) { Panels.share(bench) }, line(),
            BlockItem("Export Audio…", "e", refresh: ready { bench.groove.isAudible }) { Panels.export(bench) },
        ])

        /// The undo manager of the text field being edited, if there is one.
        func typing() -> UndoManager? { (NSApp.keyWindow?.firstResponder as? NSText)?.undoManager }
        /// The caret may stay in the search field while the bench is being changed. The last thing done is taken back first.
        func text(_ can: KeyPath<UndoManager, Bool>) -> UndoManager? {
            guard let u = typing(), u[keyPath: can] else { return nil }
            return !isFree() || bench.typedAt > bench.lastChange || !(bench.undo[keyPath: can] || bench.pending != nil) ? u : nil
        }
        let edit = menu("Edit", [
            BlockItem("Undo", "z", refresh: { i in
                let own = text(\.canUndo), u = own ?? bench.undo, coming = own == nil ? bench.pending : nil
                i.title = coming.map { u.undoMenuTitle(forUndoActionName: $0) } ?? u.undoMenuItemTitle
                return (u.canUndo || coming != nil) && (own != nil || isFree())
            }) { if let u = text(\.canUndo) { u.undo() } else { bench.performUndo() } },
            BlockItem("Redo", "Z", .command, refresh: { i in
                let own = text(\.canRedo), u = own ?? bench.undo
                i.title = u.redoMenuItemTitle; return u.canRedo && (own != nil || isFree())
            }) { if let u = text(\.canRedo) { u.redo() } else { bench.performRedo() } }, line(),
            standard("Cut", #selector(NSText.cut(_:)), "x"), standard("Copy", #selector(NSText.copy(_:)), "c"),
            standard("Paste", #selector(NSText.paste(_:)), "v"), standard("Select All", #selector(NSText.selectAll(_:)), "a"), line(),
            BlockItem("Find a Sound…", "f", refresh: ready()) { bench.findASound() },
        ])

        let view = menu("View", [
            BlockItem("Show Catalogue", "l", refresh: titled { bench.isCatalogueOpen ? "Hide Catalogue" : "Show Catalogue" }) { bench.isCatalogueOpen.toggle() },
            line(),
            standard("Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control]),
        ])

        let machine = menu("Machine", [
            BlockItem("Start", refresh: titled { bench.isRunning ? "Stop" : "Start" }) { bench.toggleRunning() },
            BlockItem("Record", "r", refresh: titled { bench.isRecording ? "Stop Recording" : "Record" }) { bench.toggleRecording() },
            BlockItem("Silence", ".", refresh: ready()) { bench.hush() }, line(),
            BlockItem("New Sounds", "n", refresh: ready()) { bench.newParts() },
            BlockItem("New Groove", "N", .command, refresh: ready()) { bench.newGroove() },
            // While typing, ⌘⌫ belongs to the text.
            BlockItem("Clear Groove", "\u{8}", refresh: ready { !bench.groove.isEmpty && typing() == nil }) { bench.clearGroove() }, line(),
            sub(menu("Mute", Family.allCases.map { f in
                BlockItem(f.name, "\(f.rawValue + 1)", [.command, .option], refresh: { $0.state = bench.groove.isMuted(f) ? .on : .off; return bench.isReady && isFree() }) { bench.toggleMute(f) }
            })), line(),
            BlockItem("Faster", "+", refresh: ready()) { bench.setTempo(bench.groove.tempo + 1) },
            BlockItem("Slower", "-", refresh: ready()) { bench.setTempo(bench.groove.tempo - 1) }, line(),
            BlockItem("Use Everything on This Mac", refresh: ready { bench.scope != nil }) { bench.use(only: nil) },
            sub(FreshMenu("Use Only") {
                bench.library.shelves.prefix(24).map { s in
                    BlockItem("\(s.source.name) (\(s.parts.count))", refresh: { $0.state = bench.scope == s.source ? .on : .off; return isFree() }) { bench.use(only: s.source) }
                }
            }),
        ])

        let windows = menu("Window", [
            standard("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"), standard("Zoom", #selector(NSWindow.performZoom(_:))), line(),
            standard("Bring All to Front", #selector(NSApplication.arrangeInFront(_:))),
        ])
        let help = menu("Help", [BlockItem("Service Notes", "?") { notes() }])

        let main = NSMenu()
        main.items = [app, file, edit, view, machine, windows, help].map(sub)
        NSApp.servicesMenu = services
        NSApp.windowsMenu = windows
        NSApp.helpMenu = help
        return main
    }
}
