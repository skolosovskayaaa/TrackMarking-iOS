import SwiftUI
import TrackMarkingCore
import UIKit

/// Форма наименования, дистанции, нормативного времени и заданной скорости.
struct CourseFormScreen: View {
    private enum Field: Hashable {
        case name, distance, minutes, seconds, speed
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    // Текст полей хранится у родительского экрана и остаётся доступным при возврате.
    @Binding private var draft: CourseInput //@Binding позволяет дочернему представлению читать и изменять состояние, которым владеет родительское представление.
    @Binding private var showsValidation: Bool
    @FocusState private var focusedField: Field? //Это опциональный тип (Optional).
    
    //Он может содержать значение типа Field либо отсутствие значения — nil.

    //Так мы можем представить ситуацию, когда ни одно поле не выбрано.
    private let onContinue: (CourseParameters) -> Void

    private var palette: CoursePalette { CoursePalette(colorScheme) }

    init(
        draft: Binding<CourseInput>,
        showsValidation: Binding<Bool>,
        onContinue: @escaping (CourseParameters) -> Void
    ) {
        _draft = draft
        _showsValidation = showsValidation
        self.onContinue = onContinue
    }

    var body: some View {
        let errors = validationErrors

        ScrollViewReader { scroll in
            CourseScreenLayout {
                CourseHeading(title: "Новая трасса")

                Text("Задайте параметры кросса — они помогут рассчитать контрольные точки.")
                    .font(.subheadline)
                    .foregroundStyle(palette.mutedInk)
                    .fixedSize(horizontal: false, vertical: true)

                CoursePanel {
                    field(
                        "Наименование трассы", text: $draft.name, id: .name,
                        error: errors?.name == true ? "Введите наименование трассы." : nil
                    )
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Нормативы")
                        .font(CourseTypography.section)
                        .accessibilityAddTraits(.isHeader)

                    CoursePanel {
                        VStack(alignment: .leading, spacing: 13) {
                            field(
                                "Дистанция", text: $draft.distance, id: .distance, unit: "м",
                                error: errors?.distance == true ? "Введите дистанцию больше нуля." : nil
                            )
                            CourseDivider()
                            timeFields(errors: errors)
                            CourseDivider()
                            field(
                                "Заданная скорость", text: $draft.speed, id: .speed, unit: "м/мин",
                                error: errors?.speed == true ? "Введите скорость больше нуля." : nil
                            )
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    CourseDivider()

                    Button {
                        submit(using: scroll)
                    } label: {
                        HStack(spacing: 8) {
                            Text("Продолжить")
                            Image(systemName: "arrow.right")
                                .accessibilityHidden(true)
                        }
                    }
                    .buttonStyle(CourseActionStyle(kind: .primary))
                    .courseColumn()
                    .padding(.vertical, 10)
                }
                .background(palette.canvas.ignoresSafeArea(edges: .bottom))
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }

    // Общая ошибка нулевой длительности относится сразу к минутам и секундам.
    private func timeFields(errors: CourseValidationErrors?) -> some View {
        let zeroTime = errors?.zeroTime == true
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))

        return VStack(alignment: .leading, spacing: 8) {
            Text("Нормативное время")
                .font(.subheadline.weight(.semibold))

            layout {
                field(
                    "Минуты", text: $draft.minutes, id: .minutes,
                    error: errors?.minutes == true ? "Введите целое число от 0." : nil,
                    groupHasError: zeroTime
                )
                field(
                    "Секунды", text: $draft.seconds, id: .seconds,
                    error: errors?.seconds == true ? "Введите целое число от 0 до 59." : nil,
                    groupHasError: zeroTime
                )
            }

            if zeroTime {
                CourseErrorMessage("Нормативное время должно быть больше нуля.")
            }
        }
    }

    // После попытки отправки подсказки обновляются по мере исправления полей.
    private var validationErrors: CourseValidationErrors? {
        guard showsValidation, case .invalid(let errors) = draft.validate() else {
            return nil
        }
        return errors
    }

    private func field(
        _ title: LocalizedStringKey,
        text: Binding<String>,
        id: Field,
        unit: LocalizedStringKey? = nil,
        error: LocalizedStringKey?,
        groupHasError: Bool = false
    ) -> some View {
        let hasError = error != nil || groupHasError
        let hasFocus = focusedField == id
        let border = hasError ? palette.error : (hasFocus ? palette.action : palette.outline)
        let shape = RoundedRectangle(cornerRadius: 10)
        let accessibilityTitle = unit.map { Text("\(Text(title)), \(Text($0))") } ?? Text(title)

        return VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(palette.mutedInk)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)

            HStack(spacing: 8) {
                input(text, id: id, hasUnit: unit != nil)
                    .accessibilityLabel(accessibilityTitle)
                    .focused($focusedField, equals: id)
                    .frame(minWidth: 44, maxWidth: .infinity, minHeight: 44)

                if let unit {
                    Text(unit)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(palette.mutedInk)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(palette.input, in: shape)
            .overlay {
                shape.strokeBorder(border, lineWidth: hasFocus || hasError ? 1.5 : 1)
                    .allowsHitTesting(false)
            }
            .contentShape(shape)
            .simultaneousGesture(TapGesture().onEnded { focusedField = id })

            if let error {
                CourseErrorMessage(error)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .id(id)
    }

    // Выбираем клавиатуру по назначению поля. Корректность текста,
    // в том числе вставленного из буфера обмена, проверяет метод CourseInput.validate().
    private func input(_ text: Binding<String>, id: Field, hasUnit: Bool) -> some View {
        let isName = id == .name
        let placeholder: LocalizedStringKey = isName ? "Например, Лесная трасса" : "0"
        let keyboard: UIKeyboardType = isName ? .default : (hasUnit ? .decimalPad : .numberPad)

        return TextField(
            "", text: text,
            prompt: Text(placeholder).foregroundColor(palette.mutedInk),
            axis: isName ? .vertical : .horizontal
        )
        .font(isName ? .body.weight(.medium) : .title3.weight(.semibold).monospacedDigit())
        .lineLimit(isName ? 1...4 : 1...1)
        .keyboardType(keyboard)
        .multilineTextAlignment(hasUnit ? .trailing : .leading)
    }

    /// Передаёт дальше проверенные параметры. При ошибке прокручивает форму
    /// к первому полю, которое требует исправления.
    private func submit(using scroll: ScrollViewProxy) {
        focusedField = nil
        showsValidation = true

        switch draft.validate() {
        case .valid(let course):
            onContinue(course)
        case .invalid(let errors):
            scroll.scrollTo(firstInvalidField(errors), anchor: .top)
        }
    }

    private func firstInvalidField(_ errors: CourseValidationErrors) -> Field {
        if errors.name { return .name }
        if errors.distance { return .distance }
        if errors.minutes || errors.zeroTime { return .minutes }
        if errors.seconds { return .seconds }
        return .speed
    }
}

private struct CourseErrorMessage: View {
    @Environment(\.colorScheme) private var colorScheme
    private let message: LocalizedStringKey

    init(_ message: LocalizedStringKey) {
        self.message = message
    }

    var body: some View {
        Label {
            Text(message)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "exclamationmark.circle")
                .accessibilityHidden(true)
        }
        .font(.footnote.weight(.medium))
        .foregroundStyle(CoursePalette(colorScheme).error)
    }
}

private struct CourseFormScreenPreview: View {
    @State private var draft = CourseInput(
        name: "Северная поляна", distance: "1250,5", minutes: "3", seconds: "68", speed: "350"
    )
    @State private var showsValidation = true

    var body: some View {
        NavigationStack {
            CourseFormScreen(draft: $draft, showsValidation: $showsValidation, onContinue: { _ in })
        }
    }
}

#Preview("Новая трасса · ошибка времени") {
    CourseFormScreenPreview()
        .preferredColorScheme(.light)
}

#Preview("Новая трасса · крупный текст", traits: .fixedLayout(width: 320, height: 680)) {
    CourseFormScreenPreview()
        .preferredColorScheme(.dark)
        .environment(\.dynamicTypeSize, .accessibility2)
}
