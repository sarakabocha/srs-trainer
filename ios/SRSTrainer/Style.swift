import SwiftUI

/// The same colors and sizes as Korean Lookup, so the two apps look like a pair.
enum Style {
    static let accent = Color(red: 0, green: 200 / 255, blue: 215 / 255)
    static let page = Color(red: 241 / 255, green: 241 / 255, blue: 246 / 255)
    static let secondary = Color(red: 107 / 255, green: 107 / 255, blue: 112 / 255)
    static let separator = Color(red: 240 / 255, green: 240 / 255, blue: 245 / 255)
    static let right = Color(red: 24 / 255, green: 128 / 255, blue: 56 / 255)
    static let wrong = Color(red: 200 / 255, green: 40 / 255, blue: 50 / 255)

    static let margin: CGFloat = 20
    static let inset: CGFloat = 24
    static let corner: CGFloat = 34
}

struct RowDivider: View {
    var body: some View { Style.separator.frame(height: 1.5).padding(.horizontal, Style.inset) }
}

extension View {
    func card() -> some View {
        background(.white).clipShape(.rect(cornerRadius: Style.corner, style: .continuous))
    }
    func page() -> some View { background(Style.page.ignoresSafeArea()) }
    func note() -> some View { font(.footnote.weight(.medium)).foregroundStyle(Style.secondary) }
}

struct PageTitle: View {
    let text: String
    @ScaledMetric(relativeTo: .title) private var size = 25
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.system(size: size, weight: .bold)).padding(.bottom, 5).accessibilityAddTraits(.isHeader)
    }
}

/// Tabs written as titles, as on Korean Lookup's History screen.
struct TitleTabs<Tab: Hashable & RawRepresentable & CaseIterable>: View where Tab.RawValue == String, Tab.AllCases: RandomAccessCollection {
    @Binding var tab: Tab
    @ScaledMetric(relativeTo: .title) private var size = 25

    var body: some View {
        HStack(spacing: 20) {
            ForEach(Tab.allCases, id: \.self) { item in
                Button { tab = item } label: {
                    Text(item.rawValue).font(.system(size: size, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundStyle(tab == item ? Style.accent : Style.secondary)
                        .padding(.bottom, 5)
                        .overlay(alignment: .bottom) { if tab == item { Capsule().fill(Style.accent).frame(height: 3) } }
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(tab == item ? .isSelected : [])
            }
        }
    }
}

/// A full-width button. Black on the bright accent, since white on it is too faint to read.
struct BigButton: ButtonStyle {
    var isMain = true
    /// On a white card, where a white button wouldn't show.
    var isOnCard = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.bold()).multilineTextAlignment(.center)
            .foregroundStyle(.black)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(isMain ? Style.accent : isOnCard ? Style.page : .white, in: .rect(cornerRadius: 28, style: .continuous))
            .contentShape(.rect)
            .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.6 : 1)
    }
}

extension EnvironmentValues {
    /// The whole window, side rail and safe areas included. Its middle is where the iPhone Duo folds.
    @Entry var windowSize = CGSize.zero
}

/// Two halves that keep clear of the fold on the open iPhone Duo: side by side when the screen is wide, one above the
/// other when it's turned. The rail takes space on one side only, so the halves are measured from the window's middle,
/// not from their own. On a narrow screen they simply stack.
struct Halves<First: View, Second: View>: View {
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.windowSize) private var window
    @State private var origin = CGPoint(x: Style.margin, y: 0)
    /// Takes all the height there is, with the second half's content at the bottom.
    var fills = false
    @ViewBuilder let first: First
    @ViewBuilder let second: Second

    private let gap: CGFloat = 32

    var body: some View {
        let isLarge = width == .regular && window.width > 0
        let isWide = isLarge && window.width > window.height
        let isTall = isLarge && !isWide && fills
        let layout = isWide ? AnyLayout(HStackLayout(alignment: .top, spacing: gap)) : AnyLayout(VStackLayout(spacing: isTall ? gap : 14))
        layout {
            first
                .frame(width: isWide ? max(window.width / 2 - origin.x - gap / 2, 0) : nil)
                .frame(height: isTall ? max(window.height / 2 - origin.y - gap / 2, 0) : nil)
                .frame(maxWidth: isWide ? nil : .infinity, maxHeight: fills && !isTall ? .infinity : nil, alignment: .top)
            second
                .frame(maxWidth: .infinity, maxHeight: fills && isLarge ? .infinity : nil, alignment: fills && isLarge ? .bottom : .top)
        }
        .onGeometryChange(for: CGPoint.self) { $0.frame(in: .global).origin } action: { new in
            // Scrolling moves the content, but the columns only depend on x
            guard fills || new.x != origin.x else { return }
            // Without animation, or each new card would visibly shift into place
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) { origin = new }
        }
    }
}
