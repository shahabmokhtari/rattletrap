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
    /// Secondary lettering. 5.0:1 on the light bed, 7:1 on the dark one.
    static let inkSoft = pair(0x3B4A44, 0xAEBBB5)
    static let bed = pair(0xB0C0B7, 0x23332E)
    static let drawer = pair(0xA3B4AB, 0x1C2A26)
    static let record = pair(0xA8260F, 0xFF7A5C)
}

extension Font {
    /// The lettering on the machine.
    static func stamped(_ size: CGFloat) -> Font { .custom("DINAlternate-Bold", size: size) }
}

/// A key the button also answers to, printed small beside its name.
struct Legend: View {
    var text: String
    var inverted = false
    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(inverted ? Color.bed : .inkSoft)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(inverted ? Color.bed.opacity(0.5) : Color.inkSoft.opacity(0.45), lineWidth: 1) }
            .accessibilityHidden(true)
    }
}

struct PlateButtonStyle: ButtonStyle {
    var filled = false
    var tint = Color.ink
    func makeBody(configuration: Configuration) -> some View { Plate(configuration: configuration, filled: filled, tint: tint) }

    private struct Plate: View {
        let configuration: Configuration
        var filled: Bool
        var tint: Color
        @State private var isOver = false
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var calm
        var body: some View {
            configuration.label
                .font(.stamped(16))
                .foregroundStyle(filled ? Color.bed : tint)
                .padding(.horizontal, 13).frame(height: 36)
                .background { RoundedRectangle(cornerRadius: 9, style: .continuous).fill(tint.opacity(filled ? (isOver ? 0.88 : 1) : (configuration.isPressed ? 0.18 : isOver ? 0.10 : 0))) }
                .contentShape(RoundedRectangle(cornerRadius: 9))
                .offset(y: configuration.isPressed && !calm ? 1 : 0)
                .opacity(isEnabled ? 1 : 0.4)
                .onHover { isOver = $0 }
        }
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
    var set: (Double) -> Void
    @State private var start: Double?
    @State private var isOver = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(text).font(.stamped(19)).monospacedDigit().foregroundStyle(Color.ink)
            Text(label).font(.system(size: 11)).foregroundStyle(Color.inkSoft)
        }
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.ink.opacity(isOver || start != nil ? 0.09 : 0)) }
        .contentShape(Rectangle())
        .onHover { isOver = $0; if $0 { NSCursor.resizeUpDown.push() } else { NSCursor.pop() } }
        .gesture(DragGesture(minimumDistance: 1).onChanged { g in
            let from = start ?? value
            start = from
            set(from - g.translation.height * perPoint)
        }.onEnded { _ in start = nil })
        .help(help)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label).accessibilityValue(text)
        .accessibilityAdjustableAction { set(value + ($0 == .increment ? step : -step)) }
    }
}
