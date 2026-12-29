import AppKit
import SwiftUI

extension Color {
    private static func pair(_ light: UInt32, _ dark: UInt32) -> Color {
        func c(_ h: UInt32) -> NSColor {
            NSColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1)
        }
        return Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? c(dark) : c(light) })
    }
    static let ink = pair(0x1E2A26, 0xE6ECE8)
    /// Secondary lettering. Above 4.5:1 on the bed and in the drawer, light and dark.
    static let inkSoft = pair(0x2F3D37, 0xAEBBB5)
    static let bed = pair(0xB0C0B7, 0x23332E)
    static let drawer = pair(0xA3B4AB, 0x1C2A26)
    static let record = pair(0xA8260F, 0xFF7A5C)
    static let onRecord = pair(0xFFFFFF, 0x1C2A26)
}

/// The two display settings the bench draws differently for.
@MainActor enum Comfort {
    #if HARNESS
    static let forced = ProcessInfo.processInfo.environment["PM_COMFORT"] ?? ""
    static var isCalm: Bool { forced.contains("calm") || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    static var isBold: Bool { forced.contains("bold") || NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast }
    #else
    static var isCalm: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    static var isBold: Bool { NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast }
    #endif
}

extension EnvironmentValues {
    /// Lettering grows with the machine in a large window.
    @Entry var enlarge: CGFloat = 1
    /// Somebody is typing, so the plain keys do not do what the legends say.
    @Entry var isTyping = false
}

extension Font {
    /// The lettering on the machine.
    static func stamped(_ size: CGFloat) -> Font { .custom("DINAlternate-Bold", size: size) }
}

/// A key the button also answers to, printed small beside its name.
struct Legend: View {
    var text: String
    var inverted = false
    var on = Color.bed
    @Environment(\.enlarge) private var z
    @Environment(\.isTyping) private var isTyping
    var body: some View {
        Text(text)
            .font(.system(size: 11 * z, weight: .medium)).lineLimit(1).fixedSize()
            .foregroundStyle(inverted ? on : .inkSoft)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(inverted ? on.opacity(0.5) : Color.inkSoft.opacity(0.45), lineWidth: 1) }
            .opacity(isTyping && !text.hasPrefix("⌘") ? 0.3 : 1)
            .accessibilityHidden(true)
    }
}

struct PlateButtonStyle: ButtonStyle {
    var filled = false
    var tint = Color.ink
    var on = Color.bed
    func makeBody(configuration: Configuration) -> some View { Plate(configuration: configuration, filled: filled, tint: tint, on: on) }

    private struct Plate: View {
        let configuration: Configuration
        var filled: Bool
        var tint: Color
        var on: Color
        @State private var isOver = false
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var calm
        @Environment(\.enlarge) private var z
        var body: some View {
            configuration.label
                .font(.stamped(16 * z))
                .foregroundStyle(filled ? on : tint)
                .padding(.horizontal, 13 * z).frame(height: 36 * z)
                .background { RoundedRectangle(cornerRadius: 9, style: .continuous).fill(tint.opacity(filled ? (isOver ? 0.88 : 1) : (configuration.isPressed ? 0.18 : isOver ? 0.10 : 0))) }
                .contentShape(RoundedRectangle(cornerRadius: 9))
                .offset(y: configuration.isPressed && !calm ? 1 : 0)
                .opacity(isEnabled ? 1 : 0.4)
                .onHover { isOver = $0 }
        }
    }
}

/// A value with its caption, and the arrows that say it can be changed.
struct Dial: View {
    var text: String
    var label: String
    var isMenu = false
    @Environment(\.enlarge) private var z
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Text(text).font(.stamped((isMenu ? 17 : 19) * z)).monospacedDigit().foregroundStyle(Color.ink).lineLimit(1).fixedSize()
                Image(systemName: isMenu ? "chevron.down" : "chevron.up.chevron.down").font(.system(size: 8 * z, weight: .bold)).foregroundStyle(Color.inkSoft)
            }
            .frame(height: 23 * z)
            Text(label).font(.system(size: 11 * z)).foregroundStyle(Color.inkSoft)
        }
        .padding(.horizontal, 8).padding(.vertical, 3)
    }
}

/// A menu that looks like the other controls on the machine.
struct PlateMenu<Items: View, Label: View>: View {
    var help: String
    var spoken: String?
    @ViewBuilder var items: Items
    @ViewBuilder var label: Label
    @State private var isOver = false
    var body: some View {
        Menu { items } label: {
            label.accessibilityElement(children: .ignore).accessibilityLabel(spoken ?? help).foregroundStyle(Color.ink)
                .background { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.ink.opacity(isOver ? 0.09 : 0)) }
                .contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        .onHover { isOver = $0 }
        .help(help)
    }
}

/// A number you push up and down.
struct DragNumber: View {
    var label: String
    var text: String
    var help: String
    var value: Double
    /// Change per point of travel.
    var perPoint: Double
    var step: Double
    var range: ClosedRange<Double>
    var set: (Double) -> Void
    @State private var start: Double?
    @State private var isOver = false

    var body: some View {
        Dial(text: text, label: label)
        .background { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.ink.opacity(isOver || start != nil ? 0.09 : 0)) }
        .contentShape(Rectangle())
        .onHover { isOver = $0 }
        .pointerStyle(.frameResize(position: .top))
        .gesture(DragGesture(minimumDistance: 1).onChanged { g in
            let from = start ?? value
            start = from
            set(from - g.translation.height * perPoint)
        }.onEnded { _ in start = nil })
        .help(help)
        // To VoiceOver this is a slider with a value, not a drawing that can be dragged.
        .accessibilityRepresentation {
            Slider(value: Binding(get: { value }, set: { v in set(v) }), in: range, step: step) { Text(label) }.accessibilityValue(text)
        }
    }
}
