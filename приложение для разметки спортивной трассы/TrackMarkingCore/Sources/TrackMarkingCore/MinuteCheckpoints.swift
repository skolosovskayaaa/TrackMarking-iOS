import Foundation
/// Плановая отметка полной минуты и её расстояние от старта в метрах.
public struct MinuteCheckpoint: Equatable { // структура для определения плановой минуты и соответствующего ей расстояния от старта
    public let minute: Int
    public let distanceMeters: Double //расстояние от старта для этой минуты
}

///Функция последовательно выдаёт контрольные точки, пока не закончится нормативное время или дистанция трассы.
///// в основном для тестов
public func minuteCheckpoints(for course: CourseParameters) -> AnySequence<MinuteCheckpoint> {
    let plan = MinuteCheckpointPlan(course: course)
    return AnySequence {
        var minute = 0
        return AnyIterator<MinuteCheckpoint> {
            guard minute < course.normativeMinutes else { return nil }
            minute += 1
            guard let checkpoint = plan.checkpoint(at: minute) else {
                minute = course.normativeMinutes
                return nil
            }
            return checkpoint
        }
    }
}

/// Рассчитывает отметки по заданной скорости, дистанции и нормативному времени.
struct MinuteCheckpointPlan {
    let course: CourseParameters //параметры трассы
    private let decimalSpeed: Decimal?
    private let decimalLimit: Decimal?

    /// Готовит десятичные значения один раз. Фиксированная локаль соответствует
    /// представлению чисел после преобразования в String.
    init(course: CourseParameters) {
        self.course = course //сохраняем переданные параметры
        let locale = Locale(identifier: "en_US_POSIX")
        decimalSpeed = Decimal(string: String(course.speedMetersPerMinute), locale: locale)
        decimalLimit = Decimal(string: String(course.distanceMeters), locale: locale)
    }

    /// Возвращает плановую отметку для полной минуты от 1 до норматива.
    /// Точка ровно на заданной дистанции включается в план.
    /// 1. Проверяется наличие подготовленных значений скорости и предельной дистанции.
    //2. Номер минуты преобразуется в Decimal.
    //3. Выполняется умножение скорости на номер минуты.
    //4. Проверяется, что вычисленная отметка не выходит за пределы трассы.
    func checkpoint(at minute: Int) -> MinuteCheckpoint? {
        guard minute > 0, minute <= course.normativeMinutes else { return nil } //номер минуты больше нуля и не превышает число полных минут

        // Compare decimal multiples at the course boundary (e.g. 3 × 0.1 = 0.3).
        if var speed = decimalSpeed, let limit = decimalLimit, speed > 0, limit > 0 {
            var multiplier = Decimal(minute)
            var distance = Decimal()
            if NSDecimalMultiply(&distance, &speed, &multiplier, .plain) == .noError {
                guard distance <= limit else { return nil }
                return MinuteCheckpoint(minute: minute, distanceMeters: NSDecimalNumber(decimal: distance).doubleValue)
            }
        }

        // Запасной расчёт для чисел вне диапазона Decimal или ошибки умножения.
        let distance = Double(minute) * course.speedMetersPerMinute
        guard distance <= course.distanceMeters else { return nil }
        return MinuteCheckpoint(minute: minute, distanceMeters: distance)
    }

    /// Ищет наибольший номер достигнутой отметки по накопленному расстоянию.
    /// Возвращает previous, если следующая отметка ещё впереди либо отсутствует.
    func lastReached(at distance: Double, after previous: Int) -> Int {
        guard previous < course.normativeMinutes,
              let next = checkpoint(at: previous + 1), next.distanceMeters <= distance else { return previous }
        // lower уже достигнута. upper ограничивает диапазон поиска нормативом.
        // Расстояние отметок растёт с номером минуты, поэтому диапазон можно делить.
        var lower = next.minute
        var upper = course.normativeMinutes
        while lower < upper {
            // Берём кандидата правее lower, чтобы диапазон сокращался и при двух минутах.
            let middle = lower + (upper - lower) / 2 + 1
            if let point = checkpoint(at: middle), point.distanceMeters <= distance {
                lower = middle
            } else {
                upper = middle - 1
            }
        }
        return lower
    }
}
