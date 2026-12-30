#if HARNESS
import AppKit
import SwiftUI
import Workshop

/// Test build only. Reads one command per line from a file, acts through real events, and captures its own window.
@MainActor enum Harness {
    private static var env: [String: String] { ProcessInfo.processInfo.environment }
    private static var out: URL { URL(fileURLWithPath: env["PM_OUT"] ?? NSTemporaryDirectory()) }
    private static var bench: Bench!
    private static var offset = 0

    static func makeBench() -> Bench {
        let support = env["PM_SUPPORT"].map { URL(fileURLWithPath: $0) } ?? Bench.supportFolder
        if let r = env["PM_ROOTS"] { return Bench(support: support, roots: { r.split(separator: ":").map(String.init) }) }
        return Bench(support: support)
    }

    static func start(_ b: Bench) {
        bench = b
        if env["PM_LOUD"] == nil { b.audio.volume = 0 }
        if let a = env["PM_LOOK"] { NSApp.appearance = NSAppearance(named: a == "dark" ? .darkAqua : .aqua) }
        guard let path = env["PM_SCRIPT"] else { return }
        Task {
            while true {
                try? await Task.sleep(for: .milliseconds(15))
                guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { continue }
                let lines = text.split(separator: "\n", omittingEmptySubsequences: true)
                while offset < lines.count {
                    let l = String(lines[offset]); offset += 1
                    log(String(format: "> %6.2f ", AudioEngine.now.truncatingRemainder(dividingBy: 1000)) + l)
                    await run(l)
                }
            }
        }
    }

    static func log(_ s: String) {
        let u = out.appending(path: "log.txt")
        if let h = try? FileHandle(forWritingTo: u) { h.seekToEndOfFile(); h.write(Data((s + "\n").utf8)); try? h.close() } else { try? Data((s + "\n").utf8).write(to: u) }
    }

    private static var window: NSWindow? { NSApp.windows.first { $0.identifier?.rawValue.contains("bench") ?? false } }
    private static var stage: StageNSView? {
        func find(_ v: NSView) -> StageNSView? { (v as? StageNSView) ?? v.subviews.lazy.compactMap(find).first }
        return window?.contentView.flatMap(find)
    }

    private static func run(_ line: String) async {
        let a = line.split(separator: " ").map(String.init)
        guard let w = window, let cmd = a.first else { log("no window"); return }
        switch cmd {
        case "wait": try? await Task.sleep(for: .seconds(Double(a[1])!))
        case "activate":
            NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil)
            try? await Task.sleep(for: .milliseconds(400)); log("active=\(NSApp.isActive) key=\(w.isKeyWindow)")
        case "menus":
            for m in NSApp.mainMenu?.items ?? [] { m.submenu?.update(); log("\(m.title): " + (m.submenu?.items.map { $0.isSeparatorItem ? "|" : $0.title + ($0.isHidden ? " (hidden)" : "") + ($0.isAlternate ? " (alternate)" : "") + ($0.keyEquivalentModifierMask.contains(.function) ? " fn" : "") + ($0.isEnabled ? "" : " (off)") + ($0.keyEquivalent.isEmpty ? "" : " [\($0.keyEquivalent == "\u{8}" ? "del" : $0.keyEquivalent)]") }.joined(separator: ", ") ?? "")) }
        case "ready": while !bench.isReady || bench.library.phase != .ready { try? await Task.sleep(for: .milliseconds(20)) }
        case "size": w.setContentSize(NSSize(width: Double(a[1])!, height: Double(a[2])!))
        case "look": NSApp.appearance = NSAppearance(named: a[1] == "dark" ? .darkAqua : .aqua)
        case "shot": shot(a[1], a.count > 2 ? (a[2] == "panel" ? w.attachedSheet ?? NSApp.windows.last { $0.isVisible && $0 != w } : NSApp.windows.first { $0.title.contains(a[2]) }) ?? w : w)
        case "burst":   // burst name count intervalMs
            for i in 0..<Int(a[2])! { shot(String(format: "%@-%02d", a[1], i), w); try? await Task.sleep(for: .milliseconds(Int(a[3])!)) }
        case "key": key(a[1], a.dropFirst(2).map { $0 })
        case "keys": for c in a[1] { key(String(c), []); try? await Task.sleep(for: .milliseconds(a.count > 2 ? Int(a[2])! : 90)) }
        case "type": for c in line.dropFirst(5) { post(String(c), 0, []) }
        case "menu": menu(line.dropFirst(5).components(separatedBy: " > "))
        case "well": if let v = stage { await click(v.convert(v.plan.well(Int(a[1])!), to: nil), Array(a.dropFirst(2))) }
        case "row": if let v = stage { await click(v.convert(CGPoint(x: v.plan.left + 14, y: v.plan.hole(Int(a[1])!, 0).y), to: nil), []) }
        case "pointrow": if let v = stage, let e = event(.mouseMoved, v.convert(CGPoint(x: v.plan.left + 14, y: v.plan.hole(Int(a[1])!, 0).y), to: nil)) { v.mouseMoved(with: e) }
        case "hole": if let v = stage { await click(v.convert(v.plan.hole(Int(a[1])!, Int(a[2])!), to: nil), Array(a.dropFirst(3))) }
        case "click": await click(NSPoint(x: Double(a[1])!, y: w.contentView!.bounds.height - Double(a[2])!), Array(a.dropFirst(3)))
        case "drag":    // drag x0 y0 x1 y1, from the top left
            let h = w.contentView!.bounds.height, n = 24
            let p = a.dropFirst().compactMap(Double.init)
            mouse(.leftMouseDown, NSPoint(x: p[0], y: h - p[1]))
            for i in 1...n { let t = Double(i) / Double(n); mouse(.leftMouseDragged, NSPoint(x: p[0] + (p[2] - p[0]) * t, y: h - p[1] - (p[3] - p[1]) * t)); try? await Task.sleep(for: .milliseconds(12)) }
            mouse(.leftMouseUp, NSPoint(x: p[2], y: h - p[3]))
        case "hover": if let v = stage { if let e = event(.mouseMoved, v.convert(a[1] == "hole" ? v.plan.hole(Int(a[2])!, Int(a[3])!) : v.plan.well(Int(a[1])!), to: nil)) { v.mouseMoved(with: e) } }
        case "drop": bench.take([URL(fileURLWithPath: String(line.dropFirst(5)))], at: nil)
        case "open": NSApp.delegate?.application?(NSApp, open: [URL(fileURLWithPath: String(line.dropFirst(5)))])
        case "save": bench.save(to: out.appending(path: a[1]))
        case "export": bench.export(to: out.appending(path: a[1]), loops: Int(a[2])!)
        case "cpu":
            func used() -> Double { var r = rusage(); getrusage(RUSAGE_SELF, &r); return Double(r.ru_utime.tv_sec + r.ru_stime.tv_sec) + Double(r.ru_utime.tv_usec + r.ru_stime.tv_usec) / 1e6 }
            let c = used(), t = AudioEngine.now
            try? await Task.sleep(for: .seconds(Double(a[1])!))
            var info = task_vm_info_data_t(), n = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / 4)
            _ = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n) } }
            log(String(format: "cpu %.1f%% memory %.0f MB", (used() - c) / (AudioEngine.now - t) * 100, Double(info.phys_footprint) / 1e6))
        case "times": if let n = Int(a[1]) { let rest = a.dropFirst(2).joined(separator: " "); for _ in 0..<n { await run(rest); try? await Task.sleep(for: .milliseconds(30)) } }
        case "gfx": if let v = stage { log("gfx renderer=\(v.hasRenderer) frames=\(v.framesDrawn) drawable=\(v.drawableSize) bounds=\(v.bounds) window=\(v.window != nil) device=\(v.device?.name ?? "-") visible=\(w.occlusionState.contains(.visible)) screen=\(w.screen?.frame ?? .zero) hidden=\(v.isHiddenOrHasHiddenAncestor) opaque=\(v.layer?.isOpaque ?? false) \(v.debugLink)") }
        case "state": state()
        case "contextmenu":
            if let v = stage, let m = v.menu(for: event(.rightMouseDown, v.convert(v.plan.well(Int(a[1])!), to: nil))!) { log("context: " + m.items.map(\.title).joined(separator: " | "))
                if a.count > 2, let i = m.items.firstIndex(where: { $0.title.hasPrefix(a[2...].joined(separator: " ")) }) { m.performActionForItem(at: i) }
            }
        case "ax": await ax()
        case "fps": await fps(Double(a[1])!)
        case "fullscreen": w.toggleFullScreen(nil)
        case "sleep": NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.willSleepNotification, object: nil)
        case "quit": NSApp.terminate(nil)
        default: log("unknown \(cmd)")
        }
    }

    private static func state() {
        let b = bench!, ks = b.kit.parts
        log("state running=\(b.isRunning) recording=\(b.isRecording) engine=\(b.audio.isRunning) ready=\(b.isReady) parts=\(ks.compactMap { $0 }.count) kept=\(b.kit.kept.sorted()) scope=\(b.scope?.name ?? "-") groove=\(b.groove.name) tempo=\(b.groove.tempo) swing=\(b.groove.swing) pegs=\(b.groove.lanes.map { $0.compactMap { $0 }.count }) shown=\(b.shown.flatMap { ks[$0]?.name } ?? "-") count=\(b.library.count) places=\(b.library.shelves.count) new=\(b.library.newcomers.count) heard=\(b.library.verdicts.count) notice=\(b.notice?.text ?? "-") undo=\(b.undo.canUndo ? b.undo.undoActionName : "-") redo=\(b.undo.canRedo ? b.undo.redoActionName : "-") muted=\(bench.groove.mutes ?? 0) pointed=\(b.pointed.map(String.init) ?? "-") key=\(b.shown.map(String.init) ?? "-") held=\(b.held?.name ?? "-") catalogue=\(b.isCatalogueOpen) still=\(b.stage.isStill)")
    }

    private static func fps(_ seconds: Double) async {
        let v = stage!, n = v.framesDrawn, t = AudioEngine.now
        try? await Task.sleep(for: .seconds(seconds))
        log(String(format: "fps %.1f", Double(v.framesDrawn - n) / (AudioEngine.now - t)))
    }

    /// What an assistive app would be told. Saying one is present makes SwiftUI build its tree.
    private static func ax() async {
        AXUIElementSetAttributeValue(AXUIElementCreateApplication(getpid()), "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
        NSApp.accessibilitySetValue(true, forAttribute: .init(rawValue: "AXEnhancedUserInterface"))
        try? await Task.sleep(for: .milliseconds(400))
        var n = 0
        func walk(_ e: Any, _ d: Int) {
            guard d < 40, n < 700, let o = e as? NSObject else { return }
            n += 1
            func get(_ a: NSAccessibility.Attribute, _ k: String) -> String {
                let v = o.responds(to: Selector(k)) ? o.value(forKey: k) : o.accessibilityAttributeNames().contains(a) ? o.accessibilityAttributeValue(a) : nil
                return v.map { "\($0)" } ?? ""
            }
            let role = get(.role, "accessibilityRole"), label = [get(.title, "accessibilityTitle"), get(.description, "accessibilityLabel")].filter { !$0.isEmpty }.joined(separator: " / ")
            log("ax " + String(repeating: " ", count: d) + "\(role) '\(label)' \(get(.value, "accessibilityValue").prefix(60)) <\(type(of: o))>")
            let kids = o.responds(to: #selector(NSView.accessibilityChildren)) ? o.value(forKey: "accessibilityChildren") : o.accessibilityAttributeValue(.children)
            for c in kids as? [Any] ?? [] { walk(c, d + 1) }
        }
        walk(window!, 0)
    }

    private static func menu(_ path: [String]) {
        var m = NSApp.mainMenu
        for (i, t) in path.enumerated() {
            m?.update()
            guard let item = m?.items.first(where: { $0.title.hasPrefix(t) }) else { log("menu missing: \(t) in \(m?.items.map(\.title) ?? [])"); return }
            if i == path.count - 1 {
                guard item.isEnabled else { log("menu disabled: \(t)"); return }
                m?.performActionForItem(at: m!.index(of: item))
            } else { m = item.submenu }
        }
    }

    private static func flags(_ m: [String]) -> NSEvent.ModifierFlags {
        var f: NSEvent.ModifierFlags = []
        if m.contains("cmd") { f.insert(.command) }; if m.contains("shift") { f.insert(.shift) }
        if m.contains("opt") { f.insert(.option) }; if m.contains("ctrl") { f.insert(.control) }
        return f
    }

    private static func key(_ name: String, _ mods: [String]) {
        let special: [String: (UInt16, String)] = ["space": (49, " "), "return": (36, "\r"), "esc": (53, "\u{1b}"), "tab": (48, "\t"), "delete": (51, "\u{7f}"),
                                                   "up": (126, "\u{F700}"), "down": (125, "\u{F701}"), "left": (123, "\u{F702}"), "right": (124, "\u{F703}")]
        if let s = special[name] { post(s.1, s.0, flags(mods)); return }
        let i = KeyMap.fallback.firstIndex(of: name.uppercased())
        post(mods.contains("shift") ? name.uppercased() : name, i.map { KeyMap.codes[$0] } ?? 0, flags(mods))
    }

    private static func post(_ s: String, _ code: UInt16, _ f: NSEvent.ModifierFlags) {
        guard let w = NSApp.keyWindow ?? window else { return }
        for t in [NSEvent.EventType.keyDown, .keyUp] {
            if let e = NSEvent.keyEvent(with: t, location: .zero, modifierFlags: f, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber,
                                        context: nil, characters: s, charactersIgnoringModifiers: s, isARepeat: false, keyCode: code) { NSApp.postEvent(e, atStart: false) }
        }
    }

    private static func event(_ t: NSEvent.EventType, _ p: NSPoint, _ f: NSEvent.ModifierFlags = []) -> NSEvent? {
        NSEvent.mouseEvent(with: t, location: p, modifierFlags: f, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window!.windowNumber,
                           context: nil, eventNumber: 0, clickCount: t == .mouseMoved ? 0 : 1, pressure: 1)
    }
    private static func mouse(_ t: NSEvent.EventType, _ p: NSPoint, _ f: NSEvent.ModifierFlags = []) { if let e = event(t, p, f) { NSApp.postEvent(e, atStart: false) } }
    private static func click(_ p: NSPoint, _ mods: [String]) async {
        mouse(.leftMouseDown, p, flags(mods)); try? await Task.sleep(for: .milliseconds(40)); mouse(.leftMouseUp, p, flags(mods))
    }

    private typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
    private static func shot(_ name: String, _ w: NSWindow) {
        guard let s = dlsym(dlopen(nil, RTLD_NOW), "CGWindowListCreateImage"),
              let i = unsafeBitCast(s, to: Capture.self)(.null, 8, UInt32(w.windowNumber), 1 | 8)?.takeRetainedValue() else { log("no capture"); return }
        let u = out.appending(path: name + ".png")
        try? NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:])?.write(to: u)
        log("shot \(name) \(i.width)x\(i.height)")
    }
}
#endif
