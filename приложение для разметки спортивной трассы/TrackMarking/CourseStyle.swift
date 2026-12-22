import Foundation
import SwiftUI

/// Общие цвета интерфейса с вариантами для светлой и тёмной темы.
struct CoursePalette {
    private let dark: Bool

    init(_ scheme: ColorScheme) {
        dark = scheme == .dark
    }

    var canvas: Color { Color(courseHex: dark ? 0x151C18 : 0xF5F7F4) }
    var surface: Color { Color(courseHex: dark ? 0x202924 : 0xFFFFFF) }
    var input: Color { Color(courseHex: dark ? 0x19211C : 0xF7F9F7) }
    var ink: Color { Color(courseHex: dark ? 0xEDF2EA : 0x202923) }
    var mutedInk: Color { Color(courseHex: dark ? 0xBDC9BF : 0x69766E) }
    var rule: Color { Color(courseHex: dark ? 0x3F4D43 : 0xE3E9E4) }
    var outline: Color { Color(courseHex: dark ? 0x728579 : 0xB6C2B9) }
    var accentSurface: Color { Color(courseHex: dark ? 0x293E33 : 0xE8F1E9) }
    var action: Color { Color(courseHex: dark ? 0xB1DEC4 : 0x2D6848) }
    var actionInk: Color { Color(courseHex: dark ? 0x172C22 : 0xFFFFFF) }
    var error: Color { Color(courseHex: dark ? 0xFFB4A7 : 0xA13424) }
}

enum CourseTypography {
    static let display = Font.system(.largeTitle, design: .rounded).weight(.bold)
    static let section = Font.system(.title3, design: .rounded).weight(.semibold)
    static let cardTitle = Font.system(.headline, design: .rounded).weight(.semibold)
}

enum CourseSpacing {
    static let page: CGFloat = 20
    static let section: CGFloat = 18
    static let card: CGFloat = 16
}

private extension Color {
    init(courseHex value: UInt32) {
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}

/// Контейнер экранов с прокруткой, единым фоном и шириной колонки.
struct CourseScreenLayout<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        let palette = CoursePalette(colorScheme)

        ScrollView {
            VStack(alignment: .leading, spacing: CourseSpacing.section) { content }
                .courseColumn()
            .padding(.top, 12)
                .padding(.bottom, 24)
        }
        .background(palette.canvas.ignoresSafeArea())
        .foregroundStyle(palette.ink)
        .tint(palette.action)
        .toolbarBackground(palette.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }
}

extension View {
    func courseColumn() -> some View {
        frame(maxWidth: 520, alignment: .leading)
            .padding(.horizontal, CourseSpacing.page)
            .frame(maxWidth: .infinity)
    }
}

struct CourseHeading: View {
    let title: LocalizedStringKey

    var body: some View {
        Text(title)
            .font(CourseTypography.display)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Общая рамка и фон для карточек параметров, предупреждений и препятствий.
struct CoursePanel<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        let palette = CoursePalette(colorScheme)
        let shape = RoundedRectangle(cornerRadius: 18)

        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.surface, in: shape)
            .overlay {
                shape.strokeBorder(palette.rule)
                    .allowsHitTesting(false)
            }
            .shadow(color: Color.black.opacity(colorScheme == .light ? 0.035 : 0), radius: 10, x: 0, y: 4)
    }
}

/// Разделитель толщиной в один пиксель с учётом масштаба экрана.
struct CourseDivider: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        Rectangle()
            .fill(CoursePalette(colorScheme).rule)
            .frame(height: 1 / max(displayScale, 1))
            .accessibilityHidden(true)
    }
}

/// Общий стиль основных, вторичных и опасных действий.
struct CourseActionStyle: ButtonStyle {
    enum Kind: Equatable {
        case primary
        case secondary
        case destructive
    }

    let kind: Kind
    @Environment(\.colorScheme) private var colorScheme

    init(kind: Kind) {
        self.kind = kind
    }

    func makeBody(configuration: Configuration) -> some View {
        let palette = CoursePalette(colorScheme)
        let shape = RoundedRectangle(cornerRadius: 12)

        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(kind == .primary ? palette.actionInk : (kind == .destructive ? palette.error : palette.action))
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(kind == .primary ? palette.action : Color.clear, in: shape)
            .overlay {
                if kind != .primary {
                    shape.strokeBorder(kind == .destructive ? palette.error.opacity(0.55) : palette.outline)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(shape)
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// Формат фактически пройденного расстояния для интерфейса, до одного знака после запятой.
func formattedDistance(_ meters: Double) -> String {
    let value = meters.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "ru_RU")))
    return "\(value) м"
}
