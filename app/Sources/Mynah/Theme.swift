import AppKit
import SwiftUI

/// Warm writing paper and plum ink. See DESIGN.md.
enum Theme {
    static let canvas = dynamic(light: 0xFAF6EF, dark: 0x231C25)
    static let sidebar = dynamic(light: 0xEFE3DF, dark: 0x301F2E)
    static let card = dynamic(light: 0xFFFCF7, dark: 0x302731)
    static let well = dynamic(light: 0xF5EDE7, dark: 0x261E28)
    static let border = dynamic(light: 0x542037, dark: 0xFFDCCE, lightAlpha: 0.12, darkAlpha: 0.12)
    static let borderStrong = dynamic(light: 0x542037, dark: 0xFFDCCE, lightAlpha: 0.25, darkAlpha: 0.24)
    static let selection = dynamic(light: 0xE7CBD0, dark: 0x58354A)
    static let ink = dynamic(light: 0x372333, dark: 0xFFF3E7)
    static let inkSecondary = dynamic(light: 0x654F59, dark: 0xD6C2C6)
    static let inkTertiary = dynamic(light: 0x78606A, dark: 0xB49FA9)
    static let onInk = dynamic(light: 0xFFFCF7, dark: 0x281825)
    static let accent = dynamic(light: 0x913B51, dark: 0xFFB398)
    static let accentFill = accent
    static let accentSoft = dynamic(light: 0x913B51, dark: 0xFFB398, lightAlpha: 0.10, darkAlpha: 0.12)
    static let live = Color(hex: 0xFFBE76)
    static let liveInk = dynamic(light: 0x874413, dark: 0xFFBE76)
    static let liveSoft = dynamic(light: 0xE78637, dark: 0xFFBE76, lightAlpha: 0.16, darkAlpha: 0.14)
    static let danger = dynamic(light: 0xB02836, dark: 0xFF858B)
    static let dangerSoft = dynamic(light: 0xB02836, dark: 0xFF858B, lightAlpha: 0.10, darkAlpha: 0.16)
    static let ok = dynamic(light: 0x356B50, dark: 0x9AD7B3)
    static let pill = Color(hex: 0x352133)
    static let pillText = Color(hex: 0xFFF3E7)
    static let peach = Color(hex: 0xFFB398)

    // MARK: type

    /// Inter (bundled, assets/fonts) at any size and weight. The weights sit a little
    /// lighter than the system's names suggest, as Inter is drawn for: medium 510,
    /// semibold 590. Falls back to the system face if the font file is missing.
    static func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        guard interRegistered else { return .system(size: size, weight: weight) }
        let wght: CGFloat
        switch weight {
        case .medium: wght = 510
        case .semibold: wght = 590
        case .bold, .heavy, .black: wght = 680
        case .light, .thin, .ultraLight: wght = 340
        default: wght = 400
        }
        let descriptor = NSFontDescriptor(fontAttributes: [
            .family: "Inter Variable",
            .variation: [0x7767_6874: wght],  // the 'wght' axis
        ])
        guard let font = NSFont(descriptor: descriptor, size: size) else { return .system(size: size, weight: weight) }
        return Font(font as CTFont)
    }

    private static let interRegistered: Bool = {
        guard let url = Bundle.main.url(forResource: "InterVariable", withExtension: "ttf") else { return false }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        return NSFontManager.shared.availableFontFamilies.contains("Inter Variable")
    }()

    /// A size outside the scale below.
    static func display(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font { font(size, weight) }

    /// New York, the system serif. Its figures are lining (all one height, on the
    /// baseline); Georgia only has old-style figures, which read as uneven in stats.
    static func editorial(_ size: CGFloat) -> Font { .system(size: size, weight: .regular, design: .serif) }
    static let title = editorial(29)
    static let heading = font(13, .semibold)
    static let body = font(13)
    static let caption = font(11.5)
    static let stat = editorial(24).monospacedDigit()

    // MARK: metrics

    static let cardRadius: CGFloat = 14
    static let controlRadius: CGFloat = 8
    /// Badges, chips, segmented controls and the floating pills.
    static let chipRadius: CGFloat = 6
    static let sidebarWidth: CGFloat = 196

    // MARK: helpers

    private static func dynamic(light: UInt32, dark: UInt32, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(hex: isDark ? dark : light, alpha: isDark ? darkAlpha : lightAlpha)
        })
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }
}

// MARK: - Components

/// A ruled section of the page. Only the heading carries a divider.
struct Card<Content: View>: View {
    var title: String?
    var subtitle: String?
    var padding: CGFloat = 16
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                HStack(spacing: 12) {
                    Text(title).font(Theme.editorial(19)).foregroundStyle(Theme.accent)
                    RowDivider()
                }
            }
            if let subtitle {
                Text(subtitle).font(Theme.caption).foregroundStyle(Theme.inkSecondary)
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, padding / 4)
    }
}

struct FolioTabs: View {
    let labels: [String]
    @Binding var selection: String

    var body: some View {
        HStack(spacing: 24) {
            ForEach(labels, id: \.self) { label in
                Button { selection = label } label: {
                    Text(label).font(Theme.heading)
                        .foregroundStyle(selection == label ? Theme.accent : Theme.inkSecondary)
                        .padding(.vertical, 10)
                        .overlay(alignment: .bottom) {
                            if selection == label { Rectangle().fill(Theme.accent).frame(height: 2) }
                        }
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            Spacer()
        }.background(alignment: .bottom) { RowDivider() }
    }
}

struct SettingRow<Control: View>: View {
    var title: String
    var detail: String?
    @ViewBuilder var control: () -> Control

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            control().frame(width: 240, alignment: .trailing)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(Theme.heading).foregroundStyle(Theme.ink)
                if let detail {
                    Text(detail).font(Theme.caption).foregroundStyle(Theme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
    }
}

struct RowDivider: View {
    var body: some View { Rectangle().fill(Theme.border).frame(height: 1) }
}

/// A keyboard key, as a flat outlined token.
struct KeyCap: View {
    var label: String
    var symbol: String?
    var size: CGFloat = 15
    var tint: Color = Theme.ink

    var body: some View {
        HStack(spacing: size * 0.25) {
            if let symbol { Image(systemName: symbol).font(Theme.font(size * 0.8, .regular)) }
            Text(label).font(Theme.font(size, .medium))
        }
        .foregroundStyle(tint)
        .padding(.horizontal, size * 0.5)
        .frame(minWidth: size * 1.9, minHeight: size * 1.9)
        .background(RoundedRectangle(cornerRadius: min(4, size * 0.3), style: .continuous).fill(Theme.well))
        .overlay(RoundedRectangle(cornerRadius: min(4, size * 0.3), style: .continuous).strokeBorder(Theme.borderStrong))
    }
}

/// Paired quotation marks with a feather cut, matching assets/logo.svg.
struct MynahMark: View {
    var size: CGFloat = 22
    var tint: Color = Theme.ink
    var mono = false

    var body: some View {
        Canvas { context, _ in
            context.scaleBy(x: size / 16, y: size / 16)
            var feather = Path()
            feather.move(to: CGPoint(x: 10, y: 0))
            feather.addCurve(to: CGPoint(x: 0, y: 10), control1: CGPoint(x: 3, y: 0), control2: CGPoint(x: 0, y: 4))
            feather.addLine(to: CGPoint(x: 0, y: 16))
            feather.addCurve(to: CGPoint(x: 7, y: 9), control1: CGPoint(x: 3, y: 15), control2: CGPoint(x: 6, y: 12))
            feather.addLine(to: CGPoint(x: 3, y: 11))
            feather.addCurve(to: CGPoint(x: 10, y: 0), control1: CGPoint(x: 8, y: 7), control2: CGPoint(x: 10, y: 5))
            feather.closeSubpath()
            context.fill(feather, with: .color(tint))
            context.translateBy(x: 10, y: 0)
            context.fill(feather, with: .color(mono ? tint : Theme.accent))
        }
        .frame(width: size * 1.25, height: size)
        .accessibilityHidden(true)
    }
}

/// Coloured dot + label, used for engine and permission state.
struct StatusBadge: View {
    enum Kind { case ok, busy, warn, off }
    var kind: Kind
    var text: String

    private var colour: Color {
        switch kind {
        case .ok: return Theme.ok
        case .busy: return Theme.live
        case .warn: return Theme.danger
        case .off: return Theme.inkTertiary
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(colour).frame(width: 6, height: 6)
            Text(text).font(Theme.caption).foregroundStyle(Theme.inkSecondary).lineLimit(1)
        }
    }
}

/// `.accent` is the one filled action in a view; `.quiet` is everything else.
struct AccentButtonStyle: ButtonStyle {
    var prominent = true
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.font(12.5, .medium))
            .foregroundStyle(prominent ? Theme.onInk : Theme.ink)
            .padding(.horizontal, 12)
            .frame(minHeight: 28)
            .background(
                RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous)
                    .fill(prominent ? Theme.accentFill : Theme.card)
            )
            .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous)
                .strokeBorder(prominent ? Color.clear : Theme.borderStrong))
            .opacity(!enabled ? 0.4 : configuration.isPressed ? 0.7 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == AccentButtonStyle {
    static var accent: AccentButtonStyle { AccentButtonStyle() }
    static var quiet: AccentButtonStyle { AccentButtonStyle(prominent: false) }
}

/// A switch that takes the accent in both appearances.
struct AccentToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack {
                configuration.label
                Spacer(minLength: 0)
                ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                    Capsule().fill(configuration.isOn ? Theme.accentFill : Theme.borderStrong)
                        .frame(width: 30, height: 18)
                    Circle().fill(configuration.isOn ? Theme.onInk : Color.white).frame(width: 14, height: 14)
                        .shadow(color: .black.opacity(0.2), radius: 0.5, y: 0.5)
                        .padding(2)
                }
                .animation(.easeOut(duration: 0.15), value: configuration.isOn)
            }
        }
        .buttonStyle(.plain)
    }
}

/// Page title with a one-line description.
struct PageHeader: View {
    var title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(Theme.title).tracking(-0.2).foregroundStyle(Theme.ink)
            if let subtitle { Text(subtitle).font(Theme.body).foregroundStyle(Theme.inkSecondary) }
        }
        .padding(.bottom, 4)
    }
}

/// Native Picker restyled to sit on a card.
struct PickerField<Selection: Hashable, Content: View>: View {
    @Binding var selection: Selection
    @ViewBuilder var content: () -> Content

    var body: some View {
        Picker("", selection: $selection, content: content)
            .labelsHidden()
            .pickerStyle(.menu)
            .controlSize(.regular)
            .frame(maxWidth: 240)
    }
}

/// The audio-level bars used in the overlay and on the Home page.
struct Waveform: View {
    var levels: [Float]
    var tint: Color
    var barWidth: CGFloat = 3
    var spacing: CGFloat = 3
    var minHeight: CGFloat = 4
    var maxHeight: CGFloat = 22

    var body: some View {
        HStack(alignment: .center, spacing: spacing) {
            ForEach(Array(levels.enumerated()), id: \.offset) { _, level in
                Capsule()
                    .fill(tint)
                    .frame(width: barWidth, height: minHeight + CGFloat(level) * (maxHeight - minHeight))
            }
        }
        .animation(.easeOut(duration: 0.055), value: levels)
    }
}

/// A static engraving for the margins, distinct from the live level meter.
struct SoundLines: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            for index in 0...15 {
                let t = CGFloat(index) / 15
                var line = Path()
                line.move(to: CGPoint(x: 0, y: h * (0.36 + 0.46 * t)))
                line.addCurve(to: CGPoint(x: w, y: h * (0.22 + 0.52 * t)),
                              control1: CGPoint(x: w * 0.38, y: h * (1.65 - 1.84 * t)),
                              control2: CGPoint(x: w * 0.58, y: h * (-0.76 + 2.34 * t)))
                context.stroke(line, with: .color(Theme.accent.opacity(0.36)), lineWidth: 0.8)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
