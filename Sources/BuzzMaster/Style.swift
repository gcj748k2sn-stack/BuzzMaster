import AppKit
import SwiftUI

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat(hex >> 16 & 0xFF) / 255,
            green: CGFloat(hex >> 8 & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

enum Palette {
    static let red = NSColor(hex: 0xE9776E)  // the logo red
    static let redSoft = NSColor(hex: 0xF9D2CD)
    static let onRed = NSColor(hex: 0x2E0F0C)
    static let ink = NSColor(hex: 0x2B2A2E)
    static let quiet = NSColor(hex: 0x67616A)
    static let line = NSColor(hex: 0xE9E1DD)
    static let lineStrong = NSColor(hex: 0xCFC5C0)
    static let side = NSColor(hex: 0xFAF6F4)
    static let stage = NSColor(hex: 0xF1EDEB)
    static let danger = NSColor(hex: 0xA8261C)
}

extension Color {
    static let buzzRed = Color(nsColor: Palette.red)
    static let buzzRedSoft = Color(nsColor: Palette.redSoft)
    static let onBuzzRed = Color(nsColor: Palette.onRed)
    static let ink = Color(nsColor: Palette.ink)
    static let quiet = Color(nsColor: Palette.quiet)
    static let line = Color(nsColor: Palette.line)
    static let lineStrong = Color(nsColor: Palette.lineStrong)
    static let side = Color(nsColor: Palette.side)
    static let stage = Color(nsColor: Palette.stage)
}

/// The buzzer from above: ten corners, ten LED openings cut out.
struct Logo: Shape {
    func path(in rect: CGRect) -> Path {
        let middle = CGPoint(x: rect.midX, y: rect.midY)
        let unit = min(rect.width, rect.height) / 2 / 46  // the cap measures 46 from middle to corner
        func point(_ x: CGFloat, _ y: CGFloat, turn: Int) -> CGPoint {
            let angle = CGFloat(turn) * .pi / 5
            return CGPoint(
                x: middle.x + (x * cos(angle) - y * sin(angle)) * unit,
                y: middle.y + (x * sin(angle) + y * cos(angle)) * unit
            )
        }
        var path = Path()
        path.addLines((0..<10).map { point(46, 0, turn: $0) })
        path.closeSubpath()

        // A teardrop: tip at 13, round end with radius 5.5 around 29.
        let tip: CGFloat = 13, center: CGFloat = 29, radius: CGFloat = 5.5
        let half = acos(radius / (center - tip))
        for turn in 0..<10 {
            let angle = Double(turn) * .pi / 5
            path.move(to: point(tip, 0, turn: turn))
            path.addArc(
                center: point(center, 0, turn: turn),
                radius: radius * unit,
                startAngle: .radians(angle + .pi + Double(half)),
                endAngle: .radians(angle + .pi - Double(half)),
                clockwise: false
            )
            path.closeSubpath()
        }
        return path
    }
}

struct LogoMark: View {
    var body: some View {
        Logo().fill(Color.buzzRed, style: FillStyle(eoFill: true))
    }
}

/// A flat row that can be selected, used in the sidebar and the tabs.
struct RowButtonStyle: ButtonStyle {
    var selected: Bool
    var selectedFill: Color = .buzzRedSoft
    var radius: CGFloat = 8
    var padding = EdgeInsets(top: 9, leading: 12, bottom: 9, trailing: 12)
    var alignment: Alignment = .leading

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: alignment)
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: radius)
                    .fill(selected ? selectedFill : configuration.isPressed ? Color.stage : .clear)
            )
            .contentShape(Rectangle())
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .bold))
            .foregroundColor(isEnabled ? .onBuzzRed : .quiet)
            .padding(.horizontal, 15)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 8).fill(isEnabled ? Color.buzzRed : .stage))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct OutlineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(configuration.isPressed ? Color.side : .white)
            )
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.lineStrong))
            .contentShape(Rectangle())
    }
}
