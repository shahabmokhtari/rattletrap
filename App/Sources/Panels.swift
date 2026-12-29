import SwiftUI
import UniformTypeIdentifiers
import Workshop

/// Everything that asks for a file. Each one slides out of the bench as a sheet.
@MainActor enum Panels {
    private static func show(_ p: NSSavePanel, _ done: @escaping (NSApplication.ModalResponse) -> Void) {
        guard let w = NSApp.windows.first(where: { $0.identifier?.rawValue == "bench" }), w.attachedSheet == nil else { return }
        p.beginSheetModal(for: w, completionHandler: done)
    }
    static func open(_ b: Bench) {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.workOrder]
        p.message = "Choose a work order. Sounds this Mac does not have are replaced by the nearest it does."
        show(p) { if $0 == .OK, let u = p.url { b.openWorkOrder(u) } }
    }
    static func strip(_ b: Bench) {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.application, .folder]
        p.canChooseDirectories = true
        p.directoryURL = URL(fileURLWithPath: "/Applications")
        p.prompt = "Look Inside"
        p.message = "Choose an app. If it makes sounds, the whole bench will be built from them."
        show(p) { if $0 == .OK, let u = p.url { b.take([u], at: nil) } }
    }
    static func save(_ b: Bench) {
        let p = NSSavePanel()
        p.allowedContentTypes = [.workOrder]
        p.nameFieldStringValue = b.groove.name
        p.message = "A work order holds the groove and a description of each sound, never the audio."
        show(p) { if $0 == .OK, let u = p.url { b.save(to: u) } }
    }
    static func share(_ b: Bench) {
        guard let u = letter(b), let v = NSApp.windows.first(where: { $0.identifier?.rawValue == "bench" })?.contentView else {
            b.say(.problem("Not shared", "The work order could not be prepared."), for: 6); return
        }
        NSSharingServicePicker(items: [u]).show(relativeTo: NSRect(x: v.bounds.midX, y: v.isFlipped ? 60 : v.bounds.maxY - 60, width: 1, height: 1), of: v, preferredEdge: .minY)
    }
    /// A copy to give away, in a folder of its own. The name may have come from a stranger's file, so it must not lead anywhere.
    static func letter(_ b: Bench) -> URL? {
        let folder = FileManager.default.temporaryDirectory.appending(path: "Shared \(UUID().uuidString)")
        let name = String(b.groove.name.map { "/:\\\0".contains($0) ? " " : $0 }.drop { $0 == "." || $0 == " " }.prefix(60))
        let u = folder.appending(path: "\(name.isEmpty ? "Groove" : name).workorder")
        guard let d = try? b.workOrder().encoded(), (try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)) != nil,
              (try? d.write(to: u)) != nil else { return nil }
        return u
    }
    static func export(_ b: Bench) {
        let p = NSSavePanel(), choice = ExportChoice()
        p.allowedContentTypes = [.wav]
        p.nameFieldStringValue = b.groove.name
        let box = NSHostingView(rootView: ExportOptions(choice: choice, seconds: b.groove.length) { [weak p] in p?.allowedContentTypes = [$0 ? UTType("com.apple.m4a-audio") ?? .mpeg4Audio : .wav] })
        box.setFrameSize(box.fittingSize)
        p.accessoryView = box
        show(p) { if $0 == .OK, let u = p.url { b.export(to: u, loops: choice.loops) } }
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
