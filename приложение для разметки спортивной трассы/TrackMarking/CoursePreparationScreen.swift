import Foundation
import SwiftUI
import TrackMarkingCore

/// Показывает проверенные параметры перед включением GPS-записи.
struct CoursePreparationScreen: View {
    @Environment(\.dismiss) private var dismiss
    let course: CourseParameters
    let onStartRecording: () -> Void

    init(course: CourseParameters, onStartRecording: @escaping () -> Void) {
        self.course = course
        self.onStartRecording = onStartRecording
    }

    var body: some View {
        CourseScreenLayout {
            CourseHeading(title: "Подготовка к записи")

            CourseParametersPanel(course: course)

            VStack(spacing: 12) {
                Button(action: onStartRecording) {
                    Label("Начать запись", systemImage: "location")
                }
                .buttonStyle(CourseActionStyle(kind: .primary))

                Button {
                    dismiss()
                } label: {
                    Label("Изменить параметры", systemImage: "pencil")
                }
                .buttonStyle(CourseActionStyle(kind: .secondary))
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }
}

private struct CoursePreparationScreenPreview: View {
    var body: some View {
        let input = CourseInput(
            name: "Кросс «Северная поляна» — длинная петля вдоль берёзовой рощи",
            distance: "1250,5",
            minutes: "3",
            seconds: "45",
            speed: "350"
        )

        if case .valid(let course) = input.validate() {
            NavigationStack {
                CoursePreparationScreen(course: course, onStartRecording: {})
            }
        }
    }
}

#Preview("Подготовка · длинное название", traits: .fixedLayout(width: 320, height: 680)) {
    CoursePreparationScreenPreview()
        .preferredColorScheme(.light)
}

#Preview("Подготовка · тёмная тема и крупный текст", traits: .fixedLayout(width: 320, height: 680)) {
    CoursePreparationScreenPreview()
        .preferredColorScheme(.dark)
        .environment(\.dynamicTypeSize, .accessibility2)
}
