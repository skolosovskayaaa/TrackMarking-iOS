import Foundation
import SwiftUI
import TrackMarkingCore

/// Одна панель параметров для подготовки к записи и просмотра готовой трассы.
struct CourseParametersPanel: View {
    @Environment(\.colorScheme) private var colorScheme
    let course: CourseParameters

    var body: some View {
        let palette = CoursePalette(colorScheme)

        CoursePanel {
            VStack(alignment: .leading, spacing: 13) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "flag.checkered")
                        .font(.headline)
                        .foregroundStyle(palette.action)
                        .frame(width: 42, height: 42)
                        .background(palette.accentSurface, in: RoundedRectangle(cornerRadius: 13))
                        .accessibilityHidden(true)
                    Text(course.name)
                        .font(.title2.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                }
                CourseDivider()
                CourseParameterRow(title: "Дистанция", value: "\(formattedDecimal(course.distanceMeters)) м")
                CourseDivider()
                CourseParameterRow(
                    title: "Нормативное время", value: "\(course.normativeMinutes) мин \(course.normativeSeconds) с"
                )
                CourseDivider()
                CourseParameterRow(
                    title: "Заданная скорость", value: "\(formattedDecimal(course.speedMetersPerMinute)) м/мин"
                )
            }
        }
    }

    private func formattedDecimal(_ value: Double) -> String {
        let text = String(value)
        return text.hasSuffix(".0") ? String(text.dropLast(2)) : text.replacingOccurrences(of: ".", with: ",")
    }
}

struct CourseParameterRow: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let title: LocalizedStringKey
    let value: String

    init(title: LocalizedStringKey, value: String) {
        self.title = title
        self.value = value
    }

    var body: some View {
        let stacked = dynamicTypeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 10))

        layout {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(CoursePalette(colorScheme).mutedInk)
                .fixedSize(horizontal: false, vertical: true)

            Text(value)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .multilineTextAlignment(stacked ? .leading : .trailing)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: stacked ? .leading : .trailing)
        }
        .accessibilityElement(children: .combine)
    }
}
