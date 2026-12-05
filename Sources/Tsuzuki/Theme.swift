import SwiftUI

enum Theme {
    static let background = Color(hex: 0x130F22)
    static let surface = Color(hex: 0x1D1733)
    static let surfaceHigh = Color(hex: 0x2B2247)
    static let accent = Color(hex: 0x9D6BFF)
    static let lavender = Color(hex: 0xCDB4FF)
    static let secondaryText = Color(hex: 0xA89DC6)

    /// Night sky behind every page: a faint violet glow from the top corner.
    static var backdrop: some View {
        ZStack {
            background
            RadialGradient(colors: [accent.opacity(0.22), .clear], center: .topLeading, startRadius: 0, endRadius: 700)
        }
        .ignoresSafeArea()
    }

    static func display(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// Remote image that fills its frame, with a quiet placeholder while loading.
struct RemoteImage: View {
    let url: String

    var body: some View {
        // the clear base takes the size it is offered; a filling image alone would push the layout wider
        Color.clear.overlay {
            AsyncImage(url: URL(string: url), transaction: Transaction(animation: .easeOut(duration: 0.2))) { phase in
                if let image = phase.image {
                    image.resizable().aspectRatio(contentMode: .fill)
                } else {
                    LinearGradient(colors: [Theme.surfaceHigh, Theme.surface], startPoint: .top, endPoint: .bottom)
                }
            }
            .allowsHitTesting(false) // the filled image overflows its frame: it must not catch the pointer of the neighbor cards
        }
        .clipped()
        .contentShape(Rectangle()) // clipped() only hides the overflow; this keeps hover and clicks inside the frame
    }
}

/// Thin purple bar for how far you got; follows the width it is given and keeps the value within 0...1.
struct ProgressBar: View {
    let value: Double
    var height: CGFloat = 3
    var color = Theme.accent

    var body: some View {
        Capsule().fill(.white.opacity(0.2)).frame(height: height)
            .overlay(alignment: .leading) {
                GeometryReader { geo in
                    Capsule().fill(color).frame(width: geo.size.width * min(max(value, 0), 1))
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Avanzamento")
            .accessibilityValue("\(Int(min(max(value, 0), 1) * 100)) per cento")
    }
}

struct SectionHeader: View {
    let title: String
    var detail: String = ""

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(Theme.display(22))
            if !detail.isEmpty {
                Text(detail).font(.callout).foregroundStyle(Theme.secondaryText)
            }
            Spacer()
        }
    }
}

/// Pill button: solid purple for the main action of a page, Liquid Glass for the others.
struct PillButtonStyle: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .foregroundStyle(.white)
            // the main action is solid purple: a tinted glass fades to grey while the window is inactive
            .background(prominent ? Theme.accent : .clear, in: Capsule())
            .glassEffect(prominent ? .identity : .regular.interactive(), in: Capsule())
            .opacity(configuration.isPressed ? 0.8 : 1)
            .contentShape(Capsule())
    }
}

/// Round glass button that pops the navigation stack; replaces the toolbar's back arrow.
struct GlassBackButton: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button { dismiss() } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 38, height: 38)
                .glassEffect(.regular.interactive(), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut("[", modifiers: .command)
        .help("Indietro")
        .accessibilityLabel("Indietro")
    }
}

/// Lifts a card slightly under the pointer, so the grid shows what will open.
struct HoverLift: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(hovering && !reduceMotion ? 1.03 : 1)
            .shadow(color: Theme.accent.opacity(hovering ? 0.35 : 0), radius: 18, y: 8)
            .animation(.easeOut(duration: 0.15), value: hovering)
            .onHover { hovering = $0 }
    }
}

extension View {
    func hoverLift() -> some View { modifier(HoverLift()) }

    /// The window toolbar stays (it holds the window buttons) but shows nothing: no title, no background.
    func chromeless() -> some View {
        toolbar(removing: .title)
            .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
    }

    /// For pages pushed on the navigation stack: no window toolbar, a glass back button instead.
    func withBackButton() -> some View {
        overlay(alignment: .topLeading) { GlassBackButton().padding(.leading, 20).padding(.top, 7).ignoresSafeArea(edges: .top) }
            .navigationBarBackButtonHidden(true)
    }
}
