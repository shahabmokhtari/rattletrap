import Carbon.HIToolbox
import MetalKit
import SwiftUI
import Workshop

/// Letters printed next to the wells, in whatever layout the user types.
enum KeyMap {
    /// Physical keys, row by row, as they sit on every Mac keyboard.
    static let codes: [UInt16] = [18, 19, 20, 21, 23, 22, 26, 28, 25, 29,
                                  12, 13, 14, 15, 17, 16, 32, 34, 31, 35,
                                  0, 1, 2, 3, 5, 4, 38, 40, 37, 41,
                                  6, 7, 8, 9, 11, 45, 46, 43, 47, 44]
    static let index = Dictionary(uniqueKeysWithValues: codes.enumerated().map { ($1, $0) })
    static let fallback = Array("1234567890QWERTYUIOPASDFGHJKL;ZXCVBNM,./").map(String.init)

    static func letters() -> [String] {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return fallback }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        return data.withUnsafeBytes { p in
            let layout = p.bindMemory(to: UCKeyboardLayout.self).baseAddress!
            return codes.enumerated().map { i, code in
                var dead: UInt32 = 0, n = 0, chars = [UniChar](repeating: 0, count: 4)
                let e = UCKeyTranslate(layout, code, UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &n, &chars)
                let s = String(utf16CodeUnits: chars, count: n).trimmingCharacters(in: .controlCharacters)
                return e == noErr && !s.isEmpty ? s.uppercased() : fallback[i]
            }
        }
    }
}

final class StageNSView: MTKView {
    let bench: Bench
    private var bed: BedRenderer?
    private var link: CADisplayLink?
    private var monitor: Any?
    private enum Region { case bed, rail }
    private var region = Region.bed { didSet { updateFocus() } }
    private var painting: Bool?
    private var lastTouched: BenchLayout.Target?
    private(set) var plan = BenchLayout(size: CGSize(width: 1180, height: 800))
    var letters = KeyMap.fallback { didSet { if letters != oldValue { describe() } } }
    /// Tells SwiftUI that something is being dragged over the bench.
    var onDrag: ((String?) -> Void)?

    init(bench: Bench) {
        self.bench = bench
        super.init(frame: .zero, device: nil)
        bed = BedRenderer(stage: bench.stage, view: self)
        delegate = bed
        isPaused = true
        enableSetNeedsDisplay = false
        layerContentsRedrawPolicy = .duringViewResize
        registerForDraggedTypes([.fileURL])
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
        bench.stage.invalidate = { [weak self] in self?.link?.isPaused = false }
        setAccessibilityElement(false)
    }
    @available(*, unavailable) required init(coder: NSCoder) { fatalError("not used") }

    var isBesideCatalogue = false
    var hasRenderer: Bool { bed != nil }
    var debugLink: String { link.map { "paused=\($0.isPaused) still=\(bench.stage.isStill)" } ?? "no link" }
    var framesDrawn: Int { bed?.framesDrawn ?? 0 }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: Drawing

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        link?.invalidate(); link = nil
        if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
        guard let window else { return }
        let l = displayLink(target: self, selector: #selector(frame(_:)))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        l.add(to: .main, forMode: .common)
        link = l
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self, e.window === self.window else { return e }
            return self.handle(e) ? nil : e
        }
        window.makeFirstResponder(self)
    }

    @objc private func frame(_ l: CADisplayLink) {
        draw()
        if bench.stage.isStill { l.isPaused = true }
    }

    override func setFrameSize(_ s: NSSize) {
        super.setFrameSize(s)
        plan = BenchLayout(size: s)
        bed?.layout = plan
        guard window != nil, s.width > 1 else { return }
        draw()
        describe()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        bed?.isDark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        bench.stage.invalidate()
    }

    // MARK: Keyboard

    private func handle(_ e: NSEvent) -> Bool {
        // Typing in the search field is typing.
        if window?.firstResponder is NSText || window?.attachedSheet != nil { return false }
        let mods = e.modifierFlags.intersection([.command, .control, .option, .shift])
        guard !mods.contains(.command), !mods.contains(.control) else { return false }
        // When nothing else has the keyboard, the machine does.
        let focused = window?.firstResponder === self || window?.firstResponder === window
        if let key = KeyMap.index[e.keyCode] {
            guard !e.isARepeat else { return true }
            if bench.isRecording { region = .bed }
            if focused, region == .rail, mods.isEmpty, bench.held == nil { enter(key); return true }
            if mods == .shift { bench.swap(key) } else if mods == .option { bench.toggleKept(key) } else { bench.press(key) }
            return true
        }
        switch Int(e.keyCode) {
        case kVK_Space:
            if NSApp.isFullKeyboardAccessEnabled, !focused { return false }
            if !e.isARepeat { bench.toggleRunning() }
            return true
        case kVK_Escape:
            if bench.held != nil { bench.held = nil } else if !focused, bench.isCatalogueOpen { bench.isCatalogueOpen = false } else if focused, region == .rail { region = .bed } else { bench.hush() }
            return true
        default: break
        }
        guard focused else { return false }
        switch Int(e.keyCode) {
        case kVK_Return, kVK_ANSI_KeypadEnter:
            if e.isARepeat { return true }
            if region == .rail, mods.isEmpty { toggleCursor() } else if mods == .shift { bench.newGroove() } else { bench.newParts() }
        case kVK_UpArrow: region == .rail ? move(0, -1) : bench.setTempo(bench.groove.tempo + (mods == .shift ? 10 : 1))
        case kVK_DownArrow: region == .rail ? move(0, 1) : bench.setTempo(bench.groove.tempo - (mods == .shift ? 10 : 1))
        case kVK_LeftArrow: region == .rail ? move(mods == .shift ? -4 : -1, 0) : bench.setSwing(bench.groove.swing - 0.05)
        case kVK_RightArrow: region == .rail ? move(mods == .shift ? 4 : 1, 0) : bench.setSwing(bench.groove.swing + 0.05)
        case kVK_Delete, kVK_ForwardDelete:
            guard region == .rail, let c = bench.stage.cursor else { return false }
            bench.setPeg(nil, lane: c.lane, step: c.step)
        case kVK_Tab:
            if mods.isEmpty, region == .bed { region = .rail } else if mods == .shift, region == .rail { region = .bed } else { region = .bed; return false }
        default: return false
        }
        return true
    }

    /// Writes the struck key into the hole under the cursor and moves on: a groove can be typed.
    private func enter(_ key: Int) {
        guard let c = bench.stage.cursor else { return }
        let lane = Family.of(key: key).rawValue
        bench.choose(key)
        bench.setPeg(Peg(key: key, velocity: 0.9), lane: lane, step: c.step)
        bench.stage.cursor = (lane, (c.step + 1) % Groove.steps)
        announceCursor()
    }

    private func toggleCursor() {
        guard let c = bench.stage.cursor else { return }
        togglePeg(c.lane, c.step)
        announceCursor()
    }

    private func move(_ dx: Int, _ dy: Int) {
        guard let c = bench.stage.cursor else { return }
        bench.stage.cursor = ((c.lane + dy + 5) % 5, (c.step + dx + Groove.steps) % Groove.steps)
        updateFocus(); announceCursor()
    }

    private func announceCursor() {
        guard let c = bench.stage.cursor else { return }
        AccessibilityNotification.Announcement(holeText(c.lane, c.step)).post()
        bench.stage.invalidate()
    }

    private func updateFocus() {
        let on = region == .rail && window?.firstResponder === self
        if on, bench.stage.cursor == nil { bench.stage.cursor = (0, 0) }
        bed?.showsFocus = on
        bench.stage.invalidate()
    }

    override func becomeFirstResponder() -> Bool { DispatchQueue.main.async { self.updateFocus() }; return true }
    override func resignFirstResponder() -> Bool { bed?.showsFocus = false; bench.stage.invalidate(); return true }
    // Unhandled keys must not beep while somebody is playing.
    override func keyDown(with event: NSEvent) {
        if event.modifierFlags.intersection([.command, .control]).isEmpty, event.keyCode != kVK_Tab { return }
        super.keyDown(with: event)
    }

    // MARK: Mouse

    private func target(_ e: NSEvent) -> BenchLayout.Target? { plan.hit(convert(e.locationInWindow, from: nil)) }

    override func mouseDown(with e: NSEvent) {
        window?.makeFirstResponder(self)
        region = .bed
        if e.modifierFlags.contains(.control) { rightMouseDown(with: e); return }
        let t = target(e)
        lastTouched = t
        switch t {
        case .well(let k):
            if bench.held != nil { bench.press(k) } else if e.modifierFlags.contains(.shift) { bench.swap(k) } else if e.modifierFlags.contains(.option) { bench.toggleKept(k) } else { bench.press(k) }
        case .hole(let l, let s):
            guard bench.isReady else { return }
            bench.undo.beginUndoGrouping()
            painting = bench.stage.pegs[l][s] == nil
            togglePeg(l, s)
            point(at: t)
        case .lane(let l): bench.toggleMute(Family(rawValue: l)!); tap()
        case nil: window?.performDrag(with: e)
        }
    }

    override func mouseDragged(with e: NSEvent) {
        let t = target(e)
        guard t != lastTouched else { return }
        lastTouched = t
        switch t {
        case .well(let k) where painting == nil: bench.strike(k, velocity: 0.8); tap()
        case .hole(let l, let s):
            guard let painting, (bench.stage.pegs[l][s] == nil) == painting else { return }
            togglePeg(l, s); tap()
        default: break
        }
    }

    override func mouseUp(with e: NSEvent) {
        if painting != nil { bench.undo.endUndoGrouping() }
        painting = nil; lastTouched = nil
    }

    private func tap() { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }

    private func togglePeg(_ l: Int, _ s: Int) {
        bench.setPeg(bench.stage.pegs[l][s] == nil ? Peg(key: bench.partForLane(l), velocity: 0.9) : nil, lane: l, step: s)
    }

    override func mouseMoved(with e: NSEvent) {
        let t = target(e)
        guard t != bench.stage.hover else { return }
        bench.stage.hover = t
        point(at: t)
        if case .well(let k) = t, !bench.isRunning { bench.show(k) }
        bench.stage.busy(until: bench.stage.now + 0.05)
        bench.stage.invalidate()
    }
    func pointAgain() { if bench.pointed != nil { point(at: bench.stage.hover) } }

    /// Five to ten keys share a lane, so a peg shows which of them it plays, and an empty hole which one it would.
    private func point(at t: BenchLayout.Target?) {
        var key: Int?, isRoom = false
        if case .hole(let l, let s)? = t { isRoom = bench.stage.pegs[l][s] == nil; key = bench.stage.pegs[l][s]?.key ?? bench.partForLane(l) }
        if bench.pointed != key { bench.pointed = key }
        // The headline speaks of the same key, also when a click or an undo has changed what is under a pointer at rest.
        if let key, !bench.isRunning, bench.shown != key || !bench.isShownByHand { bench.show(key) }
        if bench.isPointingAtRoom != isRoom { bench.isPointingAtRoom = isRoom }
        var row: Family?
        if case .lane(let l)? = t { row = Family(rawValue: l) }
        if bench.pointedRow != row { bench.pointedRow = row }
    }

    override func mouseExited(with e: NSEvent) { point(at: nil); bench.stage.hover = nil; bench.stage.invalidate() }

    override func menu(for e: NSEvent) -> NSMenu? {
        guard case .well(let k) = target(e), let part = bench.kit.parts[k] else { return nil }
        bench.show(k)
        return menu(key: k, part: part)
    }

    private func menu(key k: Int, part: Part) -> NSMenu {
        let m = NSMenu()
        m.addItem(BlockItem("Play") { [bench] in bench.strike(k) })
        m.addItem(BlockItem("Play the Whole Sound") { [bench] in bench.audition(part) })
        m.addItem(.separator())
        m.addItem(BlockItem("Swap for Another \(Family.of(key: k).singular.capitalized)") { [bench] in bench.swap(k) })
        let keep = BlockItem("Keep When Changing Sounds") { [bench] in bench.toggleKept(k) }
        keep.state = bench.kit.kept.contains(k) ? .on : .off
        m.addItem(keep)
        m.addItem(.separator())
        if bench.scope != part.source {
            m.addItem(BlockItem("Use Only \(part.source.name)") { [bench] in bench.use(only: part.source) })
        }
        m.addItem(BlockItem("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: part.path)]) })
        return m
    }

    // MARK: Dropping

    private func urls(_ s: any NSDraggingInfo) -> [URL] {
        s.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }
    override func draggingEntered(_ s: any NSDraggingInfo) -> NSDragOperation { draggingUpdated(s) }
    override func draggingUpdated(_ s: any NSDraggingInfo) -> NSDragOperation {
        guard let u = urls(s).first else { return [] }
        let t = plan.hit(convert(s.draggingLocation, from: nil))
        var over: BenchLayout.Target?
        if !u.hasDirectoryPath, u.pathExtension != "workorder", case .well = t { over = t }
        if bench.stage.hover != over { bench.stage.hover = over; bench.stage.invalidate() }
        onDrag?(u.deletingPathExtension().lastPathComponent)
        return .copy
    }
    override func draggingExited(_ s: (any NSDraggingInfo)?) { bench.stage.hover = nil; bench.stage.invalidate(); onDrag?(nil) }
    override func performDragOperation(_ s: any NSDraggingInfo) -> Bool {
        let u = urls(s)
        var key: Int?
        if case .well(let k) = plan.hit(convert(s.draggingLocation, from: nil)) { key = k }
        onDrag?(nil); bench.stage.hover = nil
        bench.held = nil
        bench.take(u, at: key)
        return !u.isEmpty
    }

    // MARK: VoiceOver

    private lazy var wells: [BenchElement] = (0..<keyCount).map { k in
        let e = BenchElement(role: .button, parent: self) { [weak self] in self?.bench.press(k) }
        e.setAccessibilityCustomActions([
            NSAccessibilityCustomAction(name: "Swap for another") { [weak self] in self?.bench.swap(k); return true },
            NSAccessibilityCustomAction(name: "Keep or release") { [weak self] in self?.bench.toggleKept(k); return true },
        ])
        return e
    }
    private lazy var lanes: [BenchElement] = (0..<5).map { l in
        let group = BenchElement(role: .group, parent: self, press: nil)
        group.setAccessibilityCustomActions([NSAccessibilityCustomAction(name: "Mute or unmute") { [weak self] in self?.bench.toggleMute(Family(rawValue: l)!); return true }])
        group.setAccessibilityChildren((0..<Groove.steps).map { s in
            BenchElement(role: .checkBox, parent: group) { [weak self] in self?.togglePeg(l, s) }
        })
        return group
    }

    override func accessibilityChildren() -> [Any]? { describe(); return wells + lanes }

    /// Brings labels and frames up to date. Cheap, and only runs when something asks.
    func describe() {
        guard window != nil else { return }
        func frame(_ c: CGPoint, _ r: CGFloat) -> NSRect { NSRect(x: c.x - r, y: bounds.height - c.y - r, width: 2 * r, height: 2 * r) }
        for k in 0..<keyCount {
            let part = bench.kit.parts[k]
            wells[k].setAccessibilityLabel(part.map { "\(letters[k]), \(Family.of(key: k).singular), \($0.title) from \($0.source.name)\(bench.kit.kept.contains(k) ? ", kept" : "")" } ?? "\(letters[k]), empty")
            wells[k].setAccessibilityFrameInParentSpace(frame(plan.well(k), plan.wellRadius))
        }
        for l in 0..<5 {
            let first = frame(plan.hole(l, 0), plan.holeRadius), all = first.union(frame(plan.hole(l, Groove.steps - 1), plan.holeRadius))
            lanes[l].setAccessibilityFrameInParentSpace(all)
            lanes[l].setAccessibilityLabel("\(Family(rawValue: l)!.name) row\(bench.stage.muted[l] ? ", muted" : "")")
            for (s, any) in (lanes[l].accessibilityChildren() ?? []).enumerated() {
                guard let e = any as? BenchElement else { continue }
                e.setAccessibilityLabel(holeText(l, s))
                e.setAccessibilityValue(bench.stage.pegs[l][s] == nil ? 0 : 1)
                e.setAccessibilityFrameInParentSpace(frame(plan.hole(l, s), plan.holeRadius).offsetBy(dx: -all.minX, dy: -all.minY))
            }
        }
    }

    private func holeText(_ l: Int, _ s: Int) -> String {
        let peg = bench.stage.pegs[l][s]
        return "\(Family(rawValue: l)!.name), step \(s + 1), \(peg.map { "\(letters[$0.key]) \(bench.kit.parts[$0.key]?.title ?? "")" } ?? "empty")"
    }
}

/// One well or hole as VoiceOver sees it.
final class BenchElement: NSAccessibilityElement {
    private let press: (@MainActor () -> Void)?
    @MainActor init(role: NSAccessibility.Role, parent: Any, press: (@MainActor () -> Void)?) {
        self.press = press
        super.init()
        setAccessibilityRole(role)
        setAccessibilityParent(parent)
    }
    override func accessibilityPerformPress() -> Bool {
        guard let press else { return false }
        MainActor.assumeIsolated { press() }
        return true
    }
}

struct Stage: NSViewRepresentable {
    let bench: Bench
    var letters: [String]
    var version: Int
    var isBesideCatalogue: Bool
    @Binding var dragged: String?

    func makeNSView(context: Context) -> StageNSView {
        let v = StageNSView(bench: bench)
        v.onDrag = { dragged = $0 }
        if !v.hasRenderer { DispatchQueue.main.async { bench.say(.problem("The bench cannot be drawn", "This Mac refused to start its graphics. The keys still play."), for: nil) } }
        return v
    }
    func updateNSView(_ v: StageNSView, context: Context) {
        v.letters = letters; v.describe()
        // Closing the catalogue hands the keyboard back to the machine.
        if v.isBesideCatalogue, !isBesideCatalogue { DispatchQueue.main.async { v.window?.makeFirstResponder(v) } }
        v.isBesideCatalogue = isBesideCatalogue
        // An undo can change what is under a pointer that has not moved.
        if bench.pointed != nil { DispatchQueue.main.async { v.pointAgain() } }
    }
}
